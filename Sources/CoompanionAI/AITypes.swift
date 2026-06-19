import Foundation

// MARK: - Context (sent to Ollama)

public struct MiniContext: Encodable, Sendable {
    public let currentTime: String
    public let userIdleSeconds: Int
    public let nextEvents: [CalendarEvent]
    public let activeReminders: [String]
    public let recentNotesCount: Int
    public let currentMiniState: String
    public let trigger: Trigger

    public init(currentTime: String, userIdleSeconds: Int,
                nextEvents: [CalendarEvent], activeReminders: [String],
                recentNotesCount: Int, currentMiniState: String, trigger: Trigger) {
        self.currentTime = currentTime
        self.userIdleSeconds = userIdleSeconds
        self.nextEvents = nextEvents
        self.activeReminders = activeReminders
        self.recentNotesCount = recentNotesCount
        self.currentMiniState = currentMiniState
        self.trigger = trigger
    }

    public struct CalendarEvent: Encodable, Sendable {
        public let title: String
        public let startsInMinutes: Int
        public let durationMinutes: Int
        public let calendarTitle: String?
        public let calendarSource: String?

        public init(
            title: String,
            startsInMinutes: Int,
            durationMinutes: Int,
            calendarTitle: String? = nil,
            calendarSource: String? = nil
        ) {
            self.title = title
            self.startsInMinutes = startsInMinutes
            self.durationMinutes = durationMinutes
            self.calendarTitle = calendarTitle
            self.calendarSource = calendarSource
        }

        enum CodingKeys: String, CodingKey {
            case title
            case startsInMinutes = "starts_in_minutes"
            case durationMinutes = "duration_minutes"
            case calendarTitle = "calendar_title"
            case calendarSource = "calendar_source"
        }
    }

    public enum Trigger: String, Encodable, Sendable {
        case heartbeat
        case urgentEvent = "urgent_event"
    }

    enum CodingKeys: String, CodingKey {
        case currentTime = "current_time"
        case userIdleSeconds = "user_idle_seconds"
        case nextEvents = "next_events"
        case activeReminders = "active_reminders"
        case recentNotesCount = "recent_notes_count"
        case currentMiniState = "current_mini_state"
        case trigger
    }
}

// MARK: - Plan (received from Ollama)

public struct BehaviorPlan: Decodable, Sendable {
    public let steps: [PlanStep]
    public let reasoning: String?

    public struct PlanStep: Decodable, Sendable {
        public let offsetSeconds: Int
        public let action: String
        public let bubble: String?
        public let sound: String?

        enum CodingKeys: String, CodingKey {
            case offsetSeconds = "offset_s"
            case action, bubble, sound
        }
    }

    enum CodingKeys: String, CodingKey {
        case steps = "plan"
        case reasoning
    }
}

// MARK: - Shared coders

public extension JSONEncoder {
    static let mini: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        return e
    }()
}

public extension JSONDecoder {
    static let mini = JSONDecoder()
}
