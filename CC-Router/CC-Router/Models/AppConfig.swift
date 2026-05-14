import Foundation

struct AppConfig: Codable, Equatable {
    var server: ServerConfig
    var providers: [String: Provider]
    var routes: [Route]
    var logLevel: String

    enum CodingKeys: String, CodingKey {
        case server
        case providers
        case routes
        case logLevel = "log_level"
    }

    static var defaults: AppConfig {
        AppConfig(
            server: ServerConfig(host: "127.0.0.1", port: 8787, authToken: ""),
            providers: [:],
            routes: [],
            logLevel: "info"
        )
    }
}

struct ServerConfig: Codable, Equatable {
    var host: String
    var port: Int
    var authToken: String

    enum CodingKeys: String, CodingKey {
        case host
        case port
        case authToken = "auth_token"
    }
}

struct ModelDef: Codable, Equatable {
    var id: String
    var contextWindow: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case contextWindow = "context_window"
    }

    init(id: String, contextWindow: Int? = nil) {
        self.id = id
        self.contextWindow = contextWindow
    }
}

struct Provider: Codable, Equatable {
    var type: ProviderType
    var apiKey: String
    var baseUrl: String
    var headers: [String: String]?
    var models: [ModelDef]

    enum CodingKeys: String, CodingKey {
        case type
        case apiKey = "api_key"
        case baseUrl = "base_url"
        case headers
        case models
    }

    init(type: ProviderType, apiKey: String, baseUrl: String, headers: [String: String]? = nil, models: [ModelDef] = []) {
        self.type = type
        self.apiKey = apiKey
        self.baseUrl = baseUrl
        self.headers = headers
        self.models = models
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(ProviderType.self, forKey: .type)
        apiKey = try container.decode(String.self, forKey: .apiKey)
        baseUrl = try container.decode(String.self, forKey: .baseUrl)
        headers = try container.decodeIfPresent([String: String].self, forKey: .headers)

        var modelsContainer = try container.nestedUnkeyedContainer(forKey: .models)
        var decoded: [ModelDef] = []
        if let count = modelsContainer.count {
            decoded.reserveCapacity(count)
        }
        while !modelsContainer.isAtEnd {
            if let str = try? modelsContainer.decode(String.self) {
                decoded.append(ModelDef(id: str))
            } else {
                let def = try modelsContainer.decode(ModelDef.self)
                decoded.append(def)
            }
        }
        models = decoded
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(apiKey, forKey: .apiKey)
        try container.encode(baseUrl, forKey: .baseUrl)
        try container.encodeIfPresent(headers, forKey: .headers)

        var modelsContainer = container.nestedUnkeyedContainer(forKey: .models)
        for model in models {
            if model.contextWindow == nil {
                try modelsContainer.encode(model.id)
            } else {
                try modelsContainer.encode(model)
            }
        }
    }
}

enum ProviderType: String, Codable, CaseIterable {
    case anthropicCompatible = "anthropic-compatible"
    case openaiCompatible = "openai-compatible"

    var displayName: String {
        switch self {
        case .anthropicCompatible: "Anthropic Compatible"
        case .openaiCompatible: "OpenAI Compatible"
        }
    }
}

struct Route: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var match: String
    var provider: String
    var model: String?

    init(id: UUID = UUID(), match: String, provider: String, model: String? = nil) {
        self.id = id
        self.match = match
        self.provider = provider
        self.model = model
    }

    enum CodingKeys: String, CodingKey {
        case match
        case provider
        case model
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        match = try container.decode(String.self, forKey: .match)
        provider = try container.decode(String.self, forKey: .provider)
        model = try container.decodeIfPresent(String.self, forKey: .model)
        id = UUID()
    }
}
