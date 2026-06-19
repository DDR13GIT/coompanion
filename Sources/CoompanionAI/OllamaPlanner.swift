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
    private let langfuse: LangfuseClient
    private var heartbeatTask:  Task<Void, Never>?
    private var urgentTask:     Task<Void, Never>?
    private var lastUrgentCall: Date = .distantPast
    private var stateProvider:  (() -> PetState)?

    public let soul: String

    public init(config: OllamaConfig = .load(), soul: String = "") {
        self.config = config
        self.soul = soul
        self.langfuse = LangfuseClient(config: config.langfuse)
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
        logger.info("Urgent calendar authorization before request — \(Self.eventAuthorizationStatusName(EKEventStore.authorizationStatus(for: .event)), privacy: .public)")
        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            logger.info("Urgent calendar access requested — granted: \(granted, privacy: .public), statusAfter: \(Self.eventAuthorizationStatusName(EKEventStore.authorizationStatus(for: .event)), privacy: .public)")
            guard granted else { return false }
        } catch {
            logger.error("Urgent calendar access request failed — \(error.localizedDescription, privacy: .public), statusAfter: \(Self.eventAuthorizationStatusName(EKEventStore.authorizationStatus(for: .event)), privacy: .public)")
            return false
        }

        let now    = Date()
        let window = Calendar.current.date(byAdding: .minute,
                                           value: config.urgentThresholdMinutes, to: now)
                     ?? now.addingTimeInterval(TimeInterval(config.urgentThresholdMinutes * 60))
        logger.info("Urgent calendar query window — start: \(Self.logDate(now), privacy: .public), end: \(Self.logDate(window), privacy: .public), calendars: all EventKit calendars")
        let pred = eventStore.predicateForEvents(withStart: now, end: window, calendars: nil)
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async { [eventStore, logger] in
                let events = eventStore.events(matching: pred).sorted { $0.startDate < $1.startDate }
                logger.info("Urgent calendar query matched \(events.count, privacy: .public) events")
                for event in events {
                    let calendarTitle = event.calendar?.title ?? "Unknown calendar"
                    let sourceTitle = event.calendar?.source?.title ?? "Unknown source"
                    logger.info("Urgent calendar event matched — title: \(event.title ?? "Untitled", privacy: .public), start: \(Self.logDate(event.startDate), privacy: .public), calendar: \(calendarTitle, privacy: .public), source: \(sourceTitle, privacy: .public)")
                }
                cont.resume(returning: !events.isEmpty)
            }
        }
    }

    // MARK: - LLM call

    private func requestPlan(trigger: MiniContext.Trigger) async {
        guard let stateProvider else { return }
        let state   = stateProvider()
        let context = await gatherer.gather(currentState: state, trigger: trigger)
        logger.debug("Requesting plan — trigger: \(String(describing: trigger), privacy: .public), state: \(String(describing: state), privacy: .public)")
        logContext(context)
        do {
            let call = try await callOllama(context: context)
            let data = call.data
            if let plan = try? Self.parsePlan(from: data) {
                captureLangfuse(
                    call: call,
                    context: context,
                    state: state,
                    parsedOutput: Self.planLogPayload(plan),
                    parserStatus: "parsed"
                )
                logger.info("Plan received — \(plan.steps.count) steps, reasoning: \(plan.reasoning ?? "none", privacy: .public)")
                onPlan?(plan)
            } else {
                captureLangfuse(
                    call: call,
                    context: context,
                    state: state,
                    parsedOutput: nil,
                    parserStatus: "parse_failed"
                )
                logger.warning("Plan parse failed — falling back to dice")
                onFallback?()
            }
        } catch {
            logger.error("Ollama call failed — \(error.localizedDescription, privacy: .public)")
            onFallback?()
        }
    }

    private func callOllama(context: MiniContext) async throws -> OllamaCall {
        guard let endpointURL = URL(string: config.endpoint) else {
            throw URLError(.badURL)
        }
        let contextJSON = String(
            data: try JSONEncoder.mini.encode(context),
            encoding: .utf8) ?? "{}"
        logger.info("LLM context JSON — \(contextJSON, privacy: .public)")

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
        - bubble text should fit in one or two short sentences, in Mini's voice, lowercase preferred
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
        let requestPayload = body
        var request = URLRequest(url: endpointURL, timeoutInterval: config.requestTimeoutSecs)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        logger.debug("POST \(self.config.endpoint, privacy: .public) — timeout: \(self.config.requestTimeoutSecs)s")
        let startedAt = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        let endedAt = Date()
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "<unreadable>"
            logger.error("HTTP \(status) from Ollama: \(body, privacy: .public)")
            captureLangfuseHTTPError(
                context: context,
                startedAt: startedAt,
                endedAt: endedAt,
                requestPayload: requestPayload,
                responseBody: body,
                status: status
            )
            throw URLError(.badServerResponse)
        }
        return OllamaCall(
            data: data,
            startedAt: startedAt,
            endedAt: endedAt,
            status: status,
            requestPayload: requestPayload,
            responsePayload: Self.jsonPayload(from: data)
        )
    }

    private func logContext(_ context: MiniContext) {
        logger.info("MiniContext prepared — trigger: \(context.trigger.rawValue, privacy: .public), events: \(context.nextEvents.count, privacy: .public), reminders: \(context.activeReminders.count, privacy: .public), notes: \(context.recentNotesCount, privacy: .public), idleSeconds: \(context.userIdleSeconds, privacy: .public)")
        for event in context.nextEvents {
            logger.info("MiniContext event — title: \(event.title, privacy: .public), startsInMinutes: \(event.startsInMinutes, privacy: .public), durationMinutes: \(event.durationMinutes, privacy: .public), calendar: \(event.calendarTitle ?? "unknown", privacy: .public), source: \(event.calendarSource ?? "unknown", privacy: .public)")
        }
    }

    private nonisolated static func logDate(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private nonisolated static func eventAuthorizationStatusName(_ status: EKAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "notDetermined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .authorized: return "authorized"
        case .fullAccess: return "fullAccess"
        case .writeOnly: return "writeOnly"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }

    private func captureLangfuse(
        call: OllamaCall,
        context: MiniContext,
        state: PetState,
        parsedOutput: Any?,
        parserStatus: String
    ) {
        var output: [String: Any] = [
            "http_status": call.status,
            "raw_ollama_response": call.responsePayload,
            "parser_status": parserStatus
        ]
        if let parsedOutput {
            output["parsed_plan"] = parsedOutput
        }
        langfuse.capture(
            LangfuseGenerationLog(
                traceId: UUID().uuidString,
                generationId: UUID().uuidString,
                name: "mini.plan.\(context.trigger.rawValue)",
                startedAt: call.startedAt,
                endedAt: call.endedAt,
                model: config.model,
                endpoint: config.endpoint,
                trigger: context.trigger,
                state: state.rawValue,
                input: AnySendable([
                    "mini_context": Self.contextPayload(context),
                    "ollama_request": call.requestPayload
                ]),
                output: AnySendable(output),
                metadata: AnySendable([
                    "state": state.rawValue,
                    "trigger": context.trigger.rawValue,
                    "screen_awareness": config.screenAwareness,
                    "duration_ms": Int(call.endedAt.timeIntervalSince(call.startedAt) * 1000)
                ])
            )
        )
    }

    private func captureLangfuseHTTPError(
        context: MiniContext,
        startedAt: Date,
        endedAt: Date,
        requestPayload: [String: Any],
        responseBody: String,
        status: Int
    ) {
        langfuse.capture(
            LangfuseGenerationLog(
                traceId: UUID().uuidString,
                generationId: UUID().uuidString,
                name: "mini.plan.\(context.trigger.rawValue)",
                startedAt: startedAt,
                endedAt: endedAt,
                model: config.model,
                endpoint: config.endpoint,
                trigger: context.trigger,
                state: stateProvider?().rawValue ?? "unknown",
                input: AnySendable([
                    "mini_context": Self.contextPayload(context),
                    "ollama_request": requestPayload
                ]),
                output: AnySendable([
                    "http_status": status,
                    "error": responseBody
                ]),
                metadata: AnySendable([
                    "trigger": context.trigger.rawValue,
                    "screen_awareness": config.screenAwareness,
                    "duration_ms": Int(endedAt.timeIntervalSince(startedAt) * 1000)
                ])
            )
        )
    }

    private nonisolated static func jsonPayload(from data: Data) -> Any {
        (try? JSONSerialization.jsonObject(with: data)) ?? (String(data: data, encoding: .utf8) ?? "<unreadable>")
    }

    private nonisolated static func contextPayload(_ context: MiniContext) -> Any {
        guard let data = try? JSONEncoder.mini.encode(context) else { return [:] }
        return jsonPayload(from: data)
    }

    private nonisolated static func planLogPayload(_ plan: BehaviorPlan) -> [String: Any] {
        [
            "reasoning": plan.reasoning ?? NSNull(),
            "steps": plan.steps.map { step in
                var payload: [String: Any] = [
                    "offset_s": step.offsetSeconds,
                    "action": step.action
                ]
                payload["bubble"] = step.bubble ?? NSNull()
                payload["sound"] = step.sound ?? NSNull()
                return payload
            }
        ]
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

private struct OllamaCall {
    let data: Data
    let startedAt: Date
    let endedAt: Date
    let status: Int
    let requestPayload: [String: Any]
    let responsePayload: Any
}
