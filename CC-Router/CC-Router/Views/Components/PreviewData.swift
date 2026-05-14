import SwiftUI

extension ConfigManager {
    static var preview: ConfigManager {
        let mgr = ConfigManager()
        mgr.config = AppConfig(
            server: ServerConfig(host: "127.0.0.1", port: 8787, authToken: "test-token-1234"),
            providers: [
                "anthropic": Provider(type: .anthropicCompatible, apiKey: "sk-ant-••••••3f7a", baseUrl: "https://api.anthropic.com", models: [
                    ModelDef(id: "claude-opus-4-20250514", contextWindow: 1_000_000),
                    ModelDef(id: "claude-sonnet-4-20250514", contextWindow: 1_000_000),
                    ModelDef(id: "claude-haiku-4-20251001", contextWindow: 200_000),
                ]),
                "openai": Provider(type: .openaiCompatible, apiKey: "sk-••••••9b2c", baseUrl: "https://api.openai.com/v1", models: [
                    ModelDef(id: "gpt-4o"),
                    ModelDef(id: "gpt-4o-mini"),
                ]),
                "ollama": Provider(type: .openaiCompatible, apiKey: "ollama", baseUrl: "http://localhost:11434/v1", models: [
                    ModelDef(id: "deepseek-chat"),
                    ModelDef(id: "qwen3:8b"),
                ]),
            ],
            routes: [
                Route(match: "*opus*", provider: "anthropic", model: "claude-opus-4-20250514"),
                Route(match: "*sonnet*", provider: "openai", model: "gpt-4o"),
                Route(match: "*haiku*", provider: "ollama", model: "deepseek-chat"),
                Route(match: "*", provider: "anthropic"),
            ],
            logLevel: "info"
        )
        return mgr
    }
}

extension ServerManager {
    static var previewRunning: ServerManager {
        let mgr = ServerManager()
        mgr.isRunning = true
        return mgr
    }

    static var previewStopped: ServerManager {
        ServerManager()
    }
}
