@preconcurrency import EventKit
import Foundation
import CoompanionCore

/// Drives periodic Ollama calls: a 120 s heartbeat + a 60 s urgent-event poll.
/// parsePlan(from:) is public+static so tests can call it directly without networking.
@MainActor
public final class OllamaPlanner {

    // MARK: - Configuration

    public static let endpoint              = URL(string: "http://localhost:11434/api/chat")!
    public static let model                 = "hf.co/yuxinlu1/gemma-4-12B-coder-fable5-composer2.5-v1-GGUF:Q4_K_M"
    public static let heartbeatInterval:    TimeInterval = 120
    public static let urgentPollInterval:   TimeInterval = 60
    public static let urgentThresholdMinutes             = 15
    public static let urgentDebounceInterval: TimeInterval = 30
    public static let requestTimeout:       TimeInterval = 45

    // MARK: - Callbacks

    public var onPlan:     ((BehaviorPlan) -> Void)?
    public var onFallback: (() -> Void)?

    // MARK: - Private state

    private let gatherer       = ContextGatherer()
    private let eventStore     = EKEventStore()
    private var heartbeatTask:  Task<Void, Never>?
    private var urgentTask:     Task<Void, Never>?
    private var lastUrgentCall: Date = .distantPast
    private var stateProvider:  (() -> PetState)?

    public init() {}

    // MARK: - Lifecycle

    public func start(currentState: @escaping () -> PetState) {
        stateProvider = currentState
        scheduleHeartbeat()
        scheduleUrgentWatch()
    }

    public func stop() {
        heartbeatTask?.cancel(); heartbeatTask = nil
        urgentTask?.cancel();    urgentTask    = nil
    }

    // MARK: - Scheduling

    private func scheduleHeartbeat() {
        heartbeatTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.requestPlan(trigger: .heartbeat)
                try? await Task.sleep(for: .seconds(Self.heartbeatInterval))
            }
        }
    }

    private func scheduleUrgentWatch() {
        urgentTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.urgentPollInterval))
                let sinceLastUrgent = Date().timeIntervalSince(self.lastUrgentCall)
                guard sinceLastUrgent > Self.urgentDebounceInterval else { continue }
                guard await self.hasUpcomingUrgentEvent() else { continue }
                self.lastUrgentCall = Date()
                await self.requestPlan(trigger: .urgentEvent)
            }
        }
    }

    private func hasUpcomingUrgentEvent() async -> Bool {
        guard (try? await eventStore.requestFullAccessToEvents()) == true else { return false }
        let now    = Date()
        let window = Calendar.current.date(byAdding: .minute,
                                           value: Self.urgentThresholdMinutes, to: now)
                     ?? now.addingTimeInterval(TimeInterval(Self.urgentThresholdMinutes * 60))
        let pred = eventStore.predicateForEvents(withStart: now, end: window, calendars: nil)
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async { [eventStore] in
                cont.resume(returning: !eventStore.events(matching: pred).isEmpty)
            }
        }
    }

    // MARK: - LLM call

    private func requestPlan(trigger: MiniContext.Trigger) async {
        guard let stateProvider else { return }
        let state   = stateProvider()
        let context = await gatherer.gather(currentState: state, trigger: trigger)
        do {
            let data = try await callOllama(context: context)
            if let plan = try? Self.parsePlan(from: data) {
                onPlan?(plan)
            } else {
                onFallback?()
            }
        } catch {
            onFallback?()
        }
    }

    private func callOllama(context: MiniContext) async throws -> Data {
        let contextJSON = String(
            data: try JSONEncoder.mini.encode(context),
            encoding: .utf8) ?? "{}"

        let systemPrompt = """
        You are Mini's behavior planner. Given the user's schedule context, plan Mini \
        the cat's behaviors for the next 120 seconds.
        Reply with ONLY valid JSON — no commentary, no markdown:
        {"plan":[{"offset_s":0,"action":"walk"},{"offset_s":30,"action":"sit","bubble":"Meeting in 5!","sound":"meow"}],"reasoning":"brief reason"}
        Rules:
        - Valid actions: idle, walk, sit, sleep, groom, meow
        - Valid sounds: meow, purr, chirp, startle
        - bubble and sound are optional; include bubble only when informing the user is important
        - offset_s must be 0–130; plan should cover the full 120 seconds
        - If a calendar event starts in ≤15 min, include a bubble step with the event title
        """
        let body: [String: Any] = [
            "model":   Self.model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user",   "content": contextJSON]
            ],
            "format": "json",
            "stream": false
        ]
        var request = URLRequest(url: Self.endpoint, timeoutInterval: Self.requestTimeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "<unreadable>"
            print("[OllamaPlanner] HTTP \(status): \(body)")
            throw URLError(.badServerResponse)
        }
        return data
    }

    // MARK: - Plan parsing (public for tests)

    private struct OllamaResponse: Decodable {
        struct Message: Decodable { let content: String }
        let message: Message
    }

    /// Parses an Ollama /api/chat response body into a BehaviorPlan.
    /// Returns nil on any parse failure so callers can fall back gracefully.
    public nonisolated static func parsePlan(from data: Data) throws -> BehaviorPlan? {
        guard let wrapper  = try? JSONDecoder.mini.decode(OllamaResponse.self, from: data),
              let content  = wrapper.message.content.data(using: .utf8),
              let rawPlan  = try? JSONDecoder.mini.decode(BehaviorPlan.self, from: content)
        else { return nil }

        let capped = rawPlan.steps.filter { $0.offsetSeconds <= 130 }
        return BehaviorPlan(steps: capped, reasoning: rawPlan.reasoning)
    }
}

