import SwiftUI
import Yams

@Observable
final class ConfigManager {
    private static let configDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".cc-router")
    private static let configFile = configDir.appendingPathComponent("config.yaml")

    var config: AppConfig = .defaults
    var configExists: Bool { FileManager.default.fileExists(atPath: Self.configFile.path) }

    private var saveTask: Task<Void, Never>?

    init() {
        if configExists {
            load()
        }
    }

    func load() {
        guard configExists else { return }
        do {
            let data = try String(contentsOf: Self.configFile, encoding: .utf8)
            let decoded = try YAMLDecoder().decode(AppConfig.self, from: data)
            config = decoded
        } catch {
            print("Failed to load config: \(error)")
        }
    }

    func save() {
        do {
            try FileManager.default.createDirectory(
                at: Self.configDir, withIntermediateDirectories: true
            )
            let encoder = YAMLEncoder()
            let yaml = try encoder.encode(config)
            try yaml.write(to: Self.configFile, atomically: true, encoding: .utf8)
        } catch {
            print("Failed to save config: \(error)")
        }
    }

    func saveDebounced() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            save()
        }
    }

    // MARK: - Providers

    func addProvider(name: String, provider: Provider) {
        config.providers[name] = provider
        save()
    }

    func updateProvider(name: String, provider: Provider) {
        config.providers[name] = provider
        save()
    }

    func removeProvider(name: String) {
        config.providers.removeValue(forKey: name)
        config.routes.removeAll { $0.provider == name }
        save()
    }

    func renameProvider(oldName: String, newName: String) {
        guard oldName != newName, let provider = config.providers[oldName] else { return }
        config.providers.removeValue(forKey: oldName)
        config.providers[newName] = provider
        for i in config.routes.indices where config.routes[i].provider == oldName {
            config.routes[i].provider = newName
        }
        save()
    }

    // MARK: - Routes

    func addRoute(_ route: Route) {
        config.routes.append(route)
        save()
    }

    func updateRoute(_ route: Route) {
        guard let idx = config.routes.firstIndex(where: { $0.id == route.id }) else { return }
        config.routes[idx] = route
        saveDebounced()
    }

    func removeRoute(at index: Int) {
        guard config.routes.indices.contains(index) else { return }
        config.routes.remove(at: index)
        save()
    }

    func moveRoute(from source: IndexSet, to destination: Int) {
        config.routes.move(fromOffsets: source, toOffset: destination)
        save()
    }

    // MARK: - Server

    func updateServer(host: String, port: Int) {
        config.server.host = host
        config.server.port = port
        save()
    }

    // MARK: - Env exports

    var envExports: String {
        var lines: [String] = []
        lines.append("export ANTHROPIC_BASE_URL=\"http://\(config.server.host):\(config.server.port)\"")
        lines.append("export ANTHROPIC_AUTH_TOKEN=\"\(config.server.authToken)\"")

        let tiers: [(envVar: String, keyword: String)] = [
            ("ANTHROPIC_DEFAULT_OPUS_MODEL", "opus"),
            ("ANTHROPIC_DEFAULT_SONNET_MODEL", "sonnet"),
            ("ANTHROPIC_DEFAULT_HAIKU_MODEL", "haiku"),
        ]
        for tier in tiers {
            for route in config.routes {
                guard route.match != "*", route.match != "**" else { continue }
                if route.match.localizedCaseInsensitiveContains(tier.keyword) {
                    let model = route.model ?? route.match
                    lines.append("export \(tier.envVar)=\"\(model)\"")
                    break
                }
            }
        }
        return lines.joined(separator: "\n")
    }
}
