import Foundation

@Observable
final class AppPreferences {
    static let shared = AppPreferences()

    private let defaults = UserDefaults.standard
    private let shellPathKey = "shellPath"

    var shellPath: String {
        didSet { defaults.set(shellPath, forKey: shellPathKey) }
    }

    init() {
        let stored = defaults.string(forKey: shellPathKey)
        if let stored, FileManager.default.fileExists(atPath: stored) {
            shellPath = stored
        } else {
            shellPath = Self.detectDefaultShell()
        }
    }

    static func detectDefaultShell() -> String {
        let zsh = "/bin/zsh"
        let bash = "/bin/bash"
        if FileManager.default.fileExists(atPath: zsh) { return zsh }
        if FileManager.default.fileExists(atPath: bash) { return bash }
        return "/bin/sh"
    }
}
