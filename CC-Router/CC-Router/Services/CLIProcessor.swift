import Foundation
import os.log

private let log = Logger(subsystem: "com.cc-router.client", category: "CLIProcessor")

// MARK: - Types

struct CommandOutput: Sendable {
    let exitCode: Int32
    let stdout: String
    let stderr: String

    var isSuccess: Bool { exitCode == 0 }
}

enum CLIError: Error, Sendable {
    case notFound(String)
    case executionFailed(Error)
    case timeout
    case failed(CommandOutput)
}

// MARK: - CLIProcessor

final class CLIProcessor {
    static let shared = CLIProcessor()

    private let queue = DispatchQueue(label: "com.cc-router.cliprocessor", qos: .userInitiated)

    private(set) var environment: [String: String] = ProcessInfo.processInfo.environment
    private var environmentLoaded = false

    var shellPath: String { AppPreferences.shared.shellPath }

    private init() {}

    // MARK: - Environment

    /// Load environment from user's interactive login shell profile.
    /// Runs `shell -i -l -c "env"` to capture PATH, mise, homebrew, etc.
    /// Results are cached — call once on app launch.
    func loadEnvironment() async {
        guard !environmentLoaded else { return }

        let shell = shellPath
        let loaded = await withCheckedContinuation { (continuation: CheckedContinuation<[String: String], Never>) in
            queue.async {
                var env = ProcessInfo.processInfo.environment

                let p = Process()
                p.executableURL = URL(fileURLWithPath: shell)
                p.arguments = ["-i", "-l", "-c", "env"]

                let pipe = Pipe()
                p.standardOutput = pipe

                do {
                    try p.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    p.waitUntilExit()

                    if let output = String(data: data, encoding: .utf8) {
                        for line in output.components(separatedBy: .newlines) {
                            if let eq = line.firstIndex(of: "=") {
                                let key = String(line[..<eq])
                                let value = String(line[line.index(after: eq)...])
                                env[key] = value
                            }
                        }
                    }
                } catch {
                    log.error("loadEnvironment failed: \(error.localizedDescription)")
                }

                continuation.resume(returning: env)
            }
        }

        let env = loaded
        environment = env
        environmentLoaded = true
        log.info("Environment loaded, PATH=\(env["PATH"]?.prefix(200) ?? "nil")")
    }

    // MARK: - Resolve

    /// Resolve full path to a command using `which` via interactive login shell.
    func resolveCommand(_ name: String) async -> String? {
        let shell = shellPath
        let env = environment
        return await withCheckedContinuation { continuation in
            queue.async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: shell)
                p.arguments = ["-i", "-l", "-c", "which \(name)"]
                p.environment = env

                let pipe = Pipe()
                p.standardOutput = pipe

                do {
                    try p.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    p.waitUntilExit()

                    guard p.terminationStatus == 0 else {
                        log.info("resolveCommand(\(name)): not found (exit \(p.terminationStatus))")
                        continuation.resume(returning: nil)
                        return
                    }

                    let path = String(data: data, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    log.info("resolveCommand(\(name)): \(path ?? "nil")")
                    continuation.resume(returning: path)
                } catch {
                    log.error("resolveCommand(\(name)) failed: \(error.localizedDescription)")
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - Execute Binary

    /// Run a binary directly with given arguments. Uses cached environment.
    /// - Parameters:
    ///   - path: Full path to the executable
    ///   - args: Arguments to pass
    ///   - timeout: Max seconds to wait (default 30)
    /// - Returns: CommandOutput with captured stdout/stderr
    func execute(_ path: String, args: [String], timeout: TimeInterval = 30) async -> Result<CommandOutput, CLIError> {
        await withCheckedContinuation { continuation in
            queue.async {
                self.runProcess(
                    executable: path,
                    args: args,
                    useShell: false,
                    timeout: timeout,
                    continuation: continuation
                )
            }
        }
    }

    /// Run a binary with streaming output via handlers.
    /// - Parameters:
    ///   - path: Full path to the executable
    ///   - args: Arguments to pass
    ///   - onOutput: Called for each stdout/stderr chunk
    ///   - onTerminate: Called when process exits
    func executeStreaming(
        _ path: String,
        args: [String],
        onOutput: @escaping @Sendable (String) -> Void,
        onTerminate: @escaping @Sendable (Int32) -> Void
    ) -> (Process, Result<CommandOutput, CLIError>)? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.environment = environment

        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe

        let outHandle = outPipe.fileHandleForReading
        let errHandle = errPipe.fileHandleForReading

        outHandle.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            onOutput(text)
        }
        errHandle.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            onOutput(text)
        }

        p.terminationHandler = { process in
            outHandle.readabilityHandler = nil
            errHandle.readabilityHandler = nil
            onTerminate(process.terminationStatus)
        }

        do {
            try p.run()
            log.info("executeStreaming: \(path) \(args.joined(separator: " ")), pid=\(p.processIdentifier)")
            return (p, .success(CommandOutput(exitCode: 0, stdout: "", stderr: "")))
        } catch {
            log.error("executeStreaming failed: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Execute Shell Command

    /// Run a command string through the user's shell with `-l -c`.
    /// Uses cached environment.
    func executeShell(_ command: String, timeout: TimeInterval = 30) async -> Result<CommandOutput, CLIError> {
        let shell = shellPath
        return await withCheckedContinuation { continuation in
            self.queue.async {
                self.runProcess(
                    executable: shell,
                    args: ["-l", "-c", command],
                    useShell: false,
                    timeout: timeout,
                    continuation: continuation
                )
            }
        }
    }

    // MARK: - Internal

    private func runProcess(
        executable: String,
        args: [String],
        useShell: Bool,
        timeout: TimeInterval,
        continuation: CheckedContinuation<Result<CommandOutput, CLIError>, Never>
    ) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = args
        p.environment = environment

        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe

        // Timeout
        var timedOut = false
        let timeoutWork = DispatchWorkItem { [weak p] in
            guard let p, p.isRunning else { return }
            timedOut = true
            p.terminate()
            log.warning("Process timed out: \(executable) \(args.joined(separator: " "))")
        }
        queue.asyncAfter(deadline: .now() + timeout, execute: timeoutWork)

        p.terminationHandler = { process in
            timeoutWork.cancel()

            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil

            if timedOut {
                continuation.resume(returning: .failure(.timeout))
                return
            }

            let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let output = CommandOutput(exitCode: process.terminationStatus, stdout: out, stderr: err)

            log.info("runProcess: \(executable) \(args.joined(separator: " ")) exit=\(process.terminationStatus)")

            if output.isSuccess {
                continuation.resume(returning: .success(output))
            } else {
                continuation.resume(returning: .failure(.failed(output)))
            }
        }

        do {
            try p.run()
            log.info("runProcess started: \(executable) \(args.joined(separator: " ")), pid=\(p.processIdentifier)")
        } catch {
            timeoutWork.cancel()
            log.error("runProcess failed: \(error.localizedDescription)")
            continuation.resume(returning: .failure(.executionFailed(error)))
        }
    }
}
