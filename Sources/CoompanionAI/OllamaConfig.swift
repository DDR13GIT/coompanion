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

    // MARK: - Defaults

    public static let `default` = OllamaConfig(
        model:                  "hf.co/yuxinlu1/gemma-4-12B-coder-fable5-composer2.5-v1-GGUF:Q4_K_M",
        endpoint:               "http://localhost:11434/api/chat",
        heartbeatIntervalSecs:  50,
        requestTimeoutSecs:     45,
        urgentPollIntervalSecs: 20,
        urgentThresholdMinutes: 15,
        urgentDebounceSecs:     30,
        screenAwareness:        true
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
    }

    private init(model: String, endpoint: String, heartbeatIntervalSecs: TimeInterval,
                 requestTimeoutSecs: TimeInterval, urgentPollIntervalSecs: TimeInterval,
                 urgentThresholdMinutes: Int, urgentDebounceSecs: TimeInterval,
                 screenAwareness: Bool) {
        self.model                  = model
        self.endpoint               = endpoint
        self.heartbeatIntervalSecs  = heartbeatIntervalSecs
        self.requestTimeoutSecs     = requestTimeoutSecs
        self.urgentPollIntervalSecs = urgentPollIntervalSecs
        self.urgentThresholdMinutes = urgentThresholdMinutes
        self.urgentDebounceSecs     = urgentDebounceSecs
        self.screenAwareness        = screenAwareness
    }
}
