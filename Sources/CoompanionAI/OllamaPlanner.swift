@preconcurrency import EventKit
import Foundation
import OSLog
import CoompanionCore

/// Drives periodic Ollama calls: heartbeat + urgent-event poll.
/// All timing/model constants come from OllamaConfig (loaded from
/// ~/Library/Application Support/Coompanion/config.json at init).
/// parsePlan(from:) is public+static so tests can call it without networking.
@MainActor
public final class OllamaPlanner {

    // MARK: - Configuration

    public let config: OllamaConfig

    // MARK: - Callbacks

    public var onPlan:     ((BehaviorPlan) -> Void)?
    public var onFallback: (() -> Void)?

    // MARK: - Private state

    private let logger      = Logger(subsystem: "com.mini.coompanion", category: "OllamaPlanner")
    private let gatherer    = ContextGatherer()
    private let eventStore  = EKEventStore()
    private var heartbeatTask:  Task<Void, Never>?
    private var urgentTask:     Task<Void, Never>?
    private var lastUrgentCall: Date = .distantPast
    private var stateProvider:  (() -> PetState)?

    public let soul: String

    public init(config: OllamaConfig = .load(), soul: String = "") {
        self.config = config
        self.soul = soul
        logger.info("OllamaPlanner init — model: \(config.model, privacy: .public), endpoint: \(config.endpoint, privacy: .public)")
    }

    // MARK: - Lifecycle

    public func start(currentState: @escaping () -> PetState) {
        stateProvider = currentState
        scheduleHeartbeat()
        scheduleUrgentWatch()
        logger.info("OllamaPlanner started — heartbeat: \(self.config.heartbeatIntervalSecs)s, urgentPoll: \(self.config.urgentPollIntervalSecs)s")
    }

    public func stop() {
        heartbeatTask?.cancel(); heartbeatTask = nil
        urgentTask?.cancel();    urgentTask    = nil
        logger.info("OllamaPlanner stopped")
    }

    // MARK: - Scheduling

    private func scheduleHeartbeat() {
        heartbeatTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.requestPlan(trigger: .heartbeat)
                try? await Task.sleep(for: .seconds(self.config.heartbeatIntervalSecs))
            }
        }
    }

    private func scheduleUrgentWatch() {
        urgentTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(self.config.urgentPollIntervalSecs))
                let sinceLastUrgent = Date().timeIntervalSince(self.lastUrgentCall)
                guard sinceLastUrgent > self.config.urgentDebounceSecs else { continue }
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
                                           value: config.urgentThresholdMinutes, to: now)
                     ?? now.addingTimeInterval(TimeInterval(config.urgentThresholdMinutes * 60))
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
        logger.debug("Requesting plan — trigger: \(String(describing: trigger), privacy: .public), state: \(String(describing: state), privacy: .public)")
        do {
            let data = try await callOllama(context: context)
            if let plan = try? Self.parsePlan(from: data) {
                logger.info("Plan received — \(plan.steps.count) steps, reasoning: \(plan.reasoning ?? "none", privacy: .public)")
                onPlan?(plan)
            } else {
                logger.warning("Plan parse failed — falling back to dice")
                onFallback?()
            }
        } catch {
            logger.error("Ollama call failed — \(error.localizedDescription, privacy: .public)")
            onFallback?()
        }
    }

    private func callOllama(context: MiniContext) async throws -> Data {
        guard let endpointURL = URL(string: config.endpoint) else {
            throw URLError(.badURL)
        }
        let contextJSON = String(
            data: try JSONEncoder.mini.encode(context),
            encoding: .utf8) ?? "{}"

        let soulSection = soul.isEmpty ? "" : "\(soul)\n\n---\n\n"
        let screenLine  = config.screenAwareness
            ? "- A screenshot of the user's current screen may be included. If so, notice what they are working on and let it color Mini's behavior or bubble — briefly, in character, only if interesting.\n"
            : ""
        let systemPrompt = """
        \(soulSection)You are Mini's behavior planner. Given the user's schedule context, \
        plan Mini's behaviors for the next 120 seconds. \
        Speech bubbles must sound exactly like Mini's voice described above — \
        short, cat-like, and in character.
        Reply with ONLY valid JSON — no commentary, no markdown:
        {"plan":[{"offset_s":0,"action":"walk"},{"offset_s":30,"action":"sit","bubble":"meeting in 8 minutes. suspicious.","sound":"meow"}],"reasoning":"brief reason"}
        Rules:
        - Valid actions: idle, walk, sit, sleep, groom, meow
        - Valid sounds: meow, purr, chirp, startle
        - bubble and sound are optional; include bubble only when the situation genuinely warrants Mini saying something
        - bubble text must be short (≤12 words), in Mini's voice, lowercase preferred
        - offset_s must be 0–130; plan should cover the full 120 seconds
        - If a calendar event starts in ≤15 min, include an agitated bubble step mentioning it in Mini's voice
        \(screenLine)
        """

        var userMessage: [String: Any] = ["role": "user", "content": contextJSON]
        if config.screenAwareness, let screenshot = ScreenCapture.captureBase64() {
            userMessage["images"] = [screenshot]
            logger.debug("Screenshot included in request")
        }

        let body: [String: Any] = [
            "model":   config.model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                userMessage
            ],
            "format": "json",
            "stream": false
        ]
        var request = URLRequest(url: endpointURL, timeoutInterval: config.requestTimeoutSecs)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        logger.debug("POST \(self.config.endpoint, privacy: .public) — timeout: \(self.config.requestTimeoutSecs)s")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "<unreadable>"
            logger.error("HTTP \(status) from Ollama: \(body, privacy: .public)")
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
