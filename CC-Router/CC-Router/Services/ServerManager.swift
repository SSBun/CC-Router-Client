import Foundation
import os.log

private let log = Logger(subsystem: "com.cc-router.client", category: "ServerManager")

@Observable
final class ServerManager {
    var isRunning = false
    var isInstalled = false
    var isInstalling = false
    var installOutput = ""

    private var configManager: ConfigManager?
    private var ccRouterPath: String?

    func setConfigManager(_ cm: ConfigManager) {
        configManager = cm
        refreshStatus()
    }

    init() {
        log.info("ServerManager init")
        Task { await initialize() }
    }

    func refreshStatus() {
        guard let cm = configManager else { return }
        checkStatus(host: cm.config.server.host, port: cm.config.server.port)
    }

    // MARK: - Initialize

    private func initialize() async {
        let cli = CLIProcessor.shared
        await cli.loadEnvironment()
        ccRouterPath = await cli.resolveCommand("cc-router")
        isInstalled = ccRouterPath != nil
        log.info("Initialized, ccRouterPath=\(self.ccRouterPath ?? "nil"), isInstalled=\(self.isInstalled)")
    }

    // MARK: - Installation

    func checkInstallation() {
        Task {
            await initialize()
        }
    }

    func installCLI() {
        guard !isInstalling else { return }
        isInstalling = true
        installOutput = ""

        Task { [weak self] in
            let result = await CLIProcessor.shared.executeShell(
                "npm install -g @ssbun/cc-router",
                timeout: 120
            )
            guard let self else { return }
            self.isInstalling = false

            switch result {
            case .success(let output):
                self.installOutput += output.stdout + output.stderr
                self.checkInstallation()
            case .failure(let error):
                switch error {
                case .failed(let output):
                    self.installOutput += output.stdout + output.stderr
                case .executionFailed(let err):
                    self.installOutput = "Failed: \(err.localizedDescription)"
                case .timeout:
                    self.installOutput = "Installation timed out"
                case .notFound(let cmd):
                    self.installOutput = "Command not found: \(cmd)"
                }
            }
        }
    }

    // MARK: - Server

    func start(config: AppConfig) {
        guard !isRunning else { return }
        guard let path = ccRouterPath else {
            log.error("Cannot start: cc-router path not resolved")
            return
        }

        Task { [weak self] in
            let result = await CLIProcessor.shared.execute(
                path,
                args: ["start", "-d", "-p", "\(config.server.port)"],
                timeout: 15
            )
            switch result {
            case .success:
                log.info("cc-router start -d succeeded")
            case .failure(let error):
                log.error("cc-router start -d failed: \(error)")
            }
            Task { @MainActor in
                self?.refreshStatus()
            }
        }
    }

    func stop() {
        log.info("stop() called, ccRouterPath=\(self.ccRouterPath ?? "nil")")

        guard let path = ccRouterPath else {
            log.error("Cannot stop: cc-router path not resolved")
            return
        }

        Task { [weak self] in
            let result = await CLIProcessor.shared.execute(path, args: ["stop"])
            switch result {
            case .success(let output):
                log.info("cc-router stop succeeded: \(output.stdout)")
            case .failure(let error):
                log.error("cc-router stop failed: \(error)")
            }
            Task { @MainActor in
                self?.refreshStatus()
            }
        }
    }

    func restart(config: AppConfig, onComplete: (() -> Void)? = nil) {
        log.info("restart() called")

        guard let path = ccRouterPath else {
            log.error("Cannot restart: cc-router path not resolved")
            return
        }

        Task { [weak self] in
            _ = await CLIProcessor.shared.execute(path, args: ["stop"])
            log.info("cc-router stop done, starting fresh")
            let result = await CLIProcessor.shared.execute(
                path,
                args: ["start", "-d", "-p", "\(config.server.port)"],
                timeout: 15
            )
            switch result {
            case .success:
                log.info("cc-router restart succeeded")
            case .failure(let error):
                log.error("cc-router restart start failed: \(error)")
            }
            Task { @MainActor in
                self?.refreshStatus()
                onComplete?()
            }
        }
    }

    // MARK: - Status

    func checkStatus(host: String, port: Int) {
        isRunning = isPortListening(host: host, port: port)
        log.info("checkStatus \(host):\(port) → isRunning=\(self.isRunning)")
    }

    private func isPortListening(host: String, port: Int) -> Bool {
        let sock = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard sock != -1 else { return false }
        defer { Darwin.close(sock) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(port).bigEndian
        inet_pton(AF_INET, host, &addr.sin_addr)

        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }
}
