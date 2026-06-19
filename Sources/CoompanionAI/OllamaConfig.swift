import Foundation

/// Runtime configuration loaded from
/// ~/Library/Application Support/Coompanion/config.json.
/// Missing keys fall back to defaults so the file is optional.
public struct OllamaConfig: Decodable, Sendable {
    public let model:                  String
    public let endpoint:               String
    public let heartbeatIntervalSecs:  TimeInterval
    public let requestTimeoutSecs:     TimeInterval
    public let urgentPollIntervalSecs: TimeInterval
    public let urgentThresholdMinutes: Int
    public let urgentDebounceSecs:     TimeInterval
    public let screenAwareness:        Bool
    public let langfuse:               LangfuseConfig

    // MARK: - Defaults

    public static let `default` = OllamaConfig(
        model:                  "hf.co/yuxinlu1/gemma-4-12B-coder-fable5-composer2.5-v1-GGUF:Q4_K_M",
        endpoint:               "http://localhost:11434/api/chat",
        heartbeatIntervalSecs:  50,
        requestTimeoutSecs:     45,
        urgentPollIntervalSecs: 20,
        urgentThresholdMinutes: 15,
        urgentDebounceSecs:     30,
        screenAwareness:        true,
        langfuse:               .disabled
    )

    // MARK: - Load

    public static func load() -> OllamaConfig {
        guard let base = FileManager.default
                .urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return .default
        }
        let url = base.appendingPathComponent("Coompanion/config.json")
        guard let data = try? Data(contentsOf: url),
              let cfg  = try? JSONDecoder.mini.decode(OllamaConfig.self, from: data) else {
            return .default
        }
        return cfg
    }

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case model
        case endpoint
        case heartbeatIntervalSecs  = "heartbeat_interval_seconds"
        case requestTimeoutSecs     = "request_timeout_seconds"
        case urgentPollIntervalSecs = "urgent_poll_interval_seconds"
        case urgentThresholdMinutes = "urgent_threshold_minutes"
        case urgentDebounceSecs     = "urgent_debounce_seconds"
        case screenAwareness        = "screen_awareness"
        case langfuse
    }

    public init(from decoder: Decoder) throws {
        let d = try decoder.container(keyedBy: CodingKeys.self)
        let def = OllamaConfig.default
        model                  = try d.decodeIfPresent(String.self,       forKey: .model)                  ?? def.model
        endpoint               = try d.decodeIfPresent(String.self,       forKey: .endpoint)               ?? def.endpoint
        heartbeatIntervalSecs  = try d.decodeIfPresent(TimeInterval.self, forKey: .heartbeatIntervalSecs)  ?? def.heartbeatIntervalSecs
        requestTimeoutSecs     = try d.decodeIfPresent(TimeInterval.self, forKey: .requestTimeoutSecs)     ?? def.requestTimeoutSecs
        urgentPollIntervalSecs = try d.decodeIfPresent(TimeInterval.self, forKey: .urgentPollIntervalSecs) ?? def.urgentPollIntervalSecs
        urgentThresholdMinutes = try d.decodeIfPresent(Int.self,          forKey: .urgentThresholdMinutes) ?? def.urgentThresholdMinutes
        urgentDebounceSecs     = try d.decodeIfPresent(TimeInterval.self, forKey: .urgentDebounceSecs)     ?? def.urgentDebounceSecs
        screenAwareness        = try d.decodeIfPresent(Bool.self,         forKey: .screenAwareness)        ?? def.screenAwareness
        langfuse               = try d.decodeIfPresent(LangfuseConfig.self, forKey: .langfuse)             ?? def.langfuse
    }

    private init(model: String, endpoint: String, heartbeatIntervalSecs: TimeInterval,
                 requestTimeoutSecs: TimeInterval, urgentPollIntervalSecs: TimeInterval,
                 urgentThresholdMinutes: Int, urgentDebounceSecs: TimeInterval,
                 screenAwareness: Bool, langfuse: LangfuseConfig) {
        self.model                  = model
        self.endpoint               = endpoint
        self.heartbeatIntervalSecs  = heartbeatIntervalSecs
        self.requestTimeoutSecs     = requestTimeoutSecs
        self.urgentPollIntervalSecs = urgentPollIntervalSecs
        self.urgentThresholdMinutes = urgentThresholdMinutes
        self.urgentDebounceSecs     = urgentDebounceSecs
        self.screenAwareness        = screenAwareness
        self.langfuse               = langfuse
    }
}

public struct LangfuseConfig: Decodable, Sendable {
    public let enabled: Bool
    public let host: String
    public let publicKey: String
    public let secretKey: String
    public let environment: String
    public let release: String?
    public let userId: String?
    public let sessionId: String?

    public static let disabled = LangfuseConfig(
        enabled: false,
        host: "https://cloud.langfuse.com",
        publicKey: "",
        secretKey: "",
        environment: "debug",
        release: nil,
        userId: nil,
        sessionId: nil
    )

    public var isUsable: Bool {
        enabled && !publicKey.isEmpty && !secretKey.isEmpty && URL(string: host) != nil
    }

    enum CodingKeys: String, CodingKey {
        case enabled
        case host
        case publicKey = "public_key"
        case secretKey = "secret_key"
        case environment
        case release
        case userId = "user_id"
        case sessionId = "session_id"
    }

    public init(from decoder: Decoder) throws {
        let d = try decoder.container(keyedBy: CodingKeys.self)
        let def = LangfuseConfig.disabled
        enabled     = try d.decodeIfPresent(Bool.self,   forKey: .enabled)     ?? def.enabled
        host        = try d.decodeIfPresent(String.self, forKey: .host)        ?? def.host
        publicKey   = try d.decodeIfPresent(String.self, forKey: .publicKey)   ?? def.publicKey
        secretKey   = try d.decodeIfPresent(String.self, forKey: .secretKey)   ?? def.secretKey
        environment = try d.decodeIfPresent(String.self, forKey: .environment) ?? def.environment
        release     = try d.decodeIfPresent(String.self, forKey: .release)
        userId      = try d.decodeIfPresent(String.self, forKey: .userId)
        sessionId   = try d.decodeIfPresent(String.self, forKey: .sessionId)
    }

    private init(
        enabled: Bool,
        host: String,
        publicKey: String,
        secretKey: String,
        environment: String,
        release: String?,
        userId: String?,
        sessionId: String?
    ) {
        self.enabled = enabled
        self.host = host
        self.publicKey = publicKey
        self.secretKey = secretKey
        self.environment = environment
        self.release = release
        self.userId = userId
        self.sessionId = sessionId
    }
}
