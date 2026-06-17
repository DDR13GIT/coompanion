# Ollama AI Brain Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Augment Mini's behavior with a local Ollama LLM (Gemma 4 12B) that pre-plans 2-minute behavior scripts from Calendar/Reminders/Notes context, with graceful fallback to the existing state machine when Ollama is offline or slow.

**Architecture:** A new `CoompanionAI` library target houses pure AI logic (`AITypes`, `ScriptQueue`, `ContextGatherer`, `OllamaPlanner`). In the app layer, `AIController` replaces `LocalController` as the single driver seam, and `BubbleOverlay` provides a floating speech-bubble panel near Mini. `AppCoordinator` changes by exactly two: swap the controller type; wire the bubble callback.

**Tech Stack:** Swift 6.0, Foundation (`URLSession`, async/await, `DispatchSource`), EventKit, `osascript` via `Process` (Notes), CoreGraphics (idle time), AppKit `NSPanel` (bubble), Ollama HTTP API at `localhost:11434`, no third-party packages.

---

## File Map

| Action | Path | Responsibility |
|--------|------|---------------|
| **New target** | `Sources/CoompanionAI/` | Library; imported by app + tests |
| Create | `Sources/CoompanionAI/AITypes.swift` | `MiniContext` (encode), `BehaviorPlan` + `PlanStep` (decode), shared JSON coders |
| Create | `Sources/CoompanionAI/ScriptQueue.swift` | Executes timestamped plan steps via `DispatchSourceTimer`; signals exhaustion |
| Create | `Sources/CoompanionAI/ContextGatherer.swift` | EventKit (Calendar + Reminders), osascript (Notes), IOKit idle time |
| Create | `Sources/CoompanionAI/OllamaPlanner.swift` | 120s heartbeat + 60s urgent-event poll; HTTP POST to Ollama; `static parsePlan(from:)` |
| Create | `Sources/Coompanion/AI/AIController.swift` | Drop-in for `LocalController`; owns ScriptQueue + fallback BehaviorBrain ticks |
| Create | `Sources/Coompanion/AI/BubbleOverlay.swift` | Non-activating floating `NSPanel`; auto-dismiss 6 s |
| Create | `Sources/Coompanion/Resources/Coompanion.entitlements` | Calendar, Reminders, automation, network client |
| Modify | `Package.swift` | Add `CoompanionAI` target; update deps for `Coompanion` + `CoompanionTests` |
| Modify | `Sources/Coompanion/AppCoordinator.swift` | Swap `LocalController` → `AIController`; wire bubble |
| Modify | `scripts/build-app.sh` | Add `codesign` with entitlements |
| Create | `Tests/CoompanionTests/AITypesTests.swift` | JSON roundtrip tests for `MiniContext` and `BehaviorPlan` |
| Create | `Tests/CoompanionTests/OllamaPlannerTests.swift` | `parsePlan(from:)` tests: valid response, malformed, 130 s cap |
| Modify | `Tests/CoompanionTests/main.swift` | Register new test suites |

---

## Task 0: Package.swift — add CoompanionAI target

**Files:**
- Modify: `Package.swift`

- [ ] **Step 1: Replace Package.swift**

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Coompanion",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CoompanionCore"),
        .target(
            name: "CoompanionAI",
            dependencies: ["CoompanionCore"]
        ),
        .executableTarget(
            name: "Coompanion",
            dependencies: ["CoompanionCore", "CoompanionAI"],
            resources: [.copy("Resources")]
        ),
        .executableTarget(
            name: "CoompanionTests",
            dependencies: ["CoompanionCore", "CoompanionAI"],
            path: "Tests/CoompanionTests"
        ),
    ]
)
```

- [ ] **Step 2: Create the source directory**

```bash
mkdir -p Sources/CoompanionAI
mkdir -p Sources/Coompanion/AI
```

- [ ] **Step 3: Verify build still compiles**

```bash
swift build 2>&1
```
Expected: build succeeds (no new source files yet, just the target declaration).

- [ ] **Step 4: Commit**

```bash
git add Package.swift
git commit -m "build: add CoompanionAI library target"
```

---

## Task 1: AI data model types

**Files:**
- Create: `Sources/CoompanionAI/AITypes.swift`
- Create: `Tests/CoompanionTests/AITypesTests.swift`
- Modify: `Tests/CoompanionTests/main.swift`

- [ ] **Step 1: Write failing tests**

Create `Tests/CoompanionTests/AITypesTests.swift`:

```swift
import Foundation
import CoompanionAI

func runAITypesTests(_ t: TestRunner) {
    t.test("MiniContext_encodesToSnakeCaseKeys") {
        let ctx = MiniContext(
            currentTime: "2026-06-17T20:00:00+06:00",
            userIdleSeconds: 10,
            nextEvents: [.init(title: "Standup", startsInMinutes: 12, durationMinutes: 30)],
            activeReminders: ["Buy groceries"],
            recentNotesCount: 2,
            currentMiniState: "idle",
            trigger: .heartbeat
        )
        guard let data = try? JSONEncoder.mini.encode(ctx),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            t.expect(false, "encode failed"); return
        }
        t.expect(dict["current_time"] != nil, "missing current_time")
        t.expect(dict["user_idle_seconds"] != nil, "missing user_idle_seconds")
        t.expect(dict["next_events"] != nil, "missing next_events")
        t.expect(dict["active_reminders"] != nil, "missing active_reminders")
        t.expect(dict["recent_notes_count"] != nil, "missing recent_notes_count")
        t.expect(dict["current_mini_state"] != nil, "missing current_mini_state")
        t.expect(dict["trigger"] != nil, "missing trigger")
    }

    t.test("MiniContext_urgentEventTriggerEncodesCorrectly") {
        let ctx = MiniContext(
            currentTime: "", userIdleSeconds: 0, nextEvents: [],
            activeReminders: [], recentNotesCount: 0,
            currentMiniState: "idle", trigger: .urgentEvent
        )
        guard let data = try? JSONEncoder.mini.encode(ctx),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let trigger = dict["trigger"] as? String else {
            t.expect(false, "encode failed"); return
        }
        t.expectEqual(trigger, "urgent_event")
    }

    t.test("BehaviorPlan_decodesFromValidJSON") {
        let json = """
        {
          "plan": [
            {"offset_s": 0, "action": "walk"},
            {"offset_s": 30, "action": "sit", "bubble": "Meeting soon!", "sound": "meow"}
          ],
          "reasoning": "test"
        }
        """.data(using: .utf8)!
        guard let plan = try? JSONDecoder.mini.decode(BehaviorPlan.self, from: json) else {
            t.expect(false, "decode failed"); return
        }
        t.expectEqual(plan.steps.count, 2)
        t.expectEqual(plan.steps[0].action, "walk")
        t.expectEqual(plan.steps[0].offsetSeconds, 0)
        t.expectEqual(plan.steps[1].bubble, "Meeting soon!")
        t.expectEqual(plan.steps[1].sound, "meow")
        t.expectEqual(plan.reasoning, "test")
    }

    t.test("BehaviorPlan_optionalFieldsDefaultToNil") {
        let json = #"{"plan":[{"offset_s":5,"action":"groom"}]}"#.data(using: .utf8)!
        guard let plan = try? JSONDecoder.mini.decode(BehaviorPlan.self, from: json) else {
            t.expect(false, "decode failed"); return
        }
        t.expect(plan.steps[0].bubble == nil, "expected nil bubble")
        t.expect(plan.steps[0].sound == nil, "expected nil sound")
        t.expect(plan.reasoning == nil, "expected nil reasoning")
    }

    t.test("CalendarEvent_encodesToSnakeCaseKeys") {
        let event = MiniContext.CalendarEvent(title: "Lunch", startsInMinutes: 60, durationMinutes: 30)
        guard let data = try? JSONEncoder.mini.encode(event),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            t.expect(false, "encode failed"); return
        }
        t.expect(dict["starts_in_minutes"] != nil, "missing starts_in_minutes")
        t.expect(dict["duration_minutes"] != nil, "missing duration_minutes")
    }
}
```

- [ ] **Step 2: Run to confirm compile failure**

```bash
swift run CoompanionTests 2>&1 | head -20
```
Expected: compile error — `CoompanionAI`, `MiniContext`, `BehaviorPlan` not defined.

- [ ] **Step 3: Create `Sources/CoompanionAI/AITypes.swift`**

```swift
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

        public init(title: String, startsInMinutes: Int, durationMinutes: Int) {
            self.title = title
            self.startsInMinutes = startsInMinutes
            self.durationMinutes = durationMinutes
        }

        enum CodingKeys: String, CodingKey {
            case title
            case startsInMinutes = "starts_in_minutes"
            case durationMinutes = "duration_minutes"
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
```

- [ ] **Step 4: Register tests in `Tests/CoompanionTests/main.swift`**

Add before `t.finish()`:
```swift
runAITypesTests(t)
```

- [ ] **Step 5: Run tests**

```bash
swift run CoompanionTests 2>&1
```
Expected: all `AITypes` tests pass, existing tests still pass.

- [ ] **Step 6: Commit**

```bash
git add Sources/CoompanionAI/AITypes.swift \
        Tests/CoompanionTests/AITypesTests.swift \
        Tests/CoompanionTests/main.swift
git commit -m "feat: add AI data model types (MiniContext, BehaviorPlan)"
```

---

## Task 2: ScriptQueue

**Files:**
- Create: `Sources/CoompanionAI/ScriptQueue.swift`

ScriptQueue's timing behavior depends on live `DispatchSourceTimer` firing — not practical to unit-test in the synchronous harness. It is verified via integration in Task 9 (smoke test).

- [ ] **Step 1: Create `Sources/CoompanionAI/ScriptQueue.swift`**

```swift
import Foundation
import CoompanionCore

/// Executes a BehaviorPlan's timestamped steps via DispatchSourceTimer.
/// Calls onCommands for each step; calls onExhausted when the plan is done.
/// Falls through to onExhausted immediately for an empty plan.
@MainActor
public final class ScriptQueue {
    public var onCommands: (([Command]) -> Void)?
    public var onBubble: ((String) -> Void)?
    public var onExhausted: (() -> Void)?

    private var pendingSteps: [BehaviorPlan.PlanStep] = []
    private var activeTimer: DispatchSourceTimer?
    private var planStartDate: Date = .distantPast

    public init() {}

    public func load(_ plan: BehaviorPlan) {
        cancel()
        pendingSteps = plan.steps.sorted { $0.offsetSeconds < $1.offsetSeconds }
        planStartDate = Date()
        scheduleNext()
    }

    public func cancel() {
        activeTimer?.cancel()
        activeTimer = nil
        pendingSteps = []
    }

    // MARK: - Private

    private func scheduleNext() {
        guard let step = pendingSteps.first else {
            onExhausted?()
            return
        }
        let elapsed = Date().timeIntervalSince(planStartDate)
        let delay = max(0, Double(step.offsetSeconds) - elapsed)
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + delay)
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.fireNextStep() }
        }
        timer.resume()
        activeTimer = timer
    }

    private func fireNextStep() {
        guard !pendingSteps.isEmpty else { return }
        let step = pendingSteps.removeFirst()

        var commands: [Command] = []
        if let state = PetState(rawValue: step.action) {
            commands.append(.playState(state))
        }
        if let soundRaw = step.sound, let sound = SoundCategory(rawValue: soundRaw) {
            commands.append(.playSound(sound))
        }
        if !commands.isEmpty { onCommands?(commands) }
        if let bubble = step.bubble { onBubble?(bubble) }

        scheduleNext()
    }
}
```

- [ ] **Step 2: Build**

```bash
swift build 2>&1
```
Expected: build succeeds.

- [ ] **Step 3: Commit**

```bash
git add Sources/CoompanionAI/ScriptQueue.swift
git commit -m "feat: add ScriptQueue — timestamped plan executor"
```

---

## Task 3: ContextGatherer

**Files:**
- Create: `Sources/CoompanionAI/ContextGatherer.swift`

Live system access (EventKit, osascript) makes this untestable in isolation. Verified via smoke test in Task 9.

- [ ] **Step 1: Create `Sources/CoompanionAI/ContextGatherer.swift`**

```swift
import EventKit
import Foundation
import CoreGraphics
import CoompanionCore

/// Gathers current user context for the Ollama prompt.
/// All methods are async; none block the main thread.
@MainActor
public final class ContextGatherer {
    private let store = EKEventStore()

    public init() {}

    public func gather(currentState: PetState, trigger: MiniContext.Trigger) async -> MiniContext {
        async let events    = fetchCalendarEvents()
        async let reminders = fetchReminders()
        async let notes     = fetchNotesCount()

        return await MiniContext(
            currentTime: ISO8601DateFormatter().string(from: Date()),
            userIdleSeconds: idleSeconds(),
            nextEvents: events,
            activeReminders: reminders,
            recentNotesCount: notes,
            currentMiniState: currentState.rawValue,
            trigger: trigger
        )
    }

    // MARK: - Calendar

    private func fetchCalendarEvents() async -> [MiniContext.CalendarEvent] {
        guard (try? await store.requestFullAccessToEvents()) == true else { return [] }
        let now = Date()
        let end = Calendar.current.date(byAdding: .hour, value: 24, to: now)!
        let pred = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        return store.events(matching: pred).prefix(3).map { event in
            MiniContext.CalendarEvent(
                title: event.title ?? "Untitled",
                startsInMinutes: max(0, Int(event.startDate.timeIntervalSince(now) / 60)),
                durationMinutes: Int(event.endDate.timeIntervalSince(event.startDate) / 60)
            )
        }
    }

    // MARK: - Reminders

    private func fetchReminders() async -> [String] {
        guard (try? await store.requestFullAccessToReminders()) == true else { return [] }
        let pred = store.predicateForIncompleteReminders(
            withDueDateStarting: nil, ending: nil, calendars: nil)
        return await withCheckedContinuation { cont in
            store.fetchReminders(matching: pred) { reminders in
                let titles = (reminders ?? []).prefix(5).compactMap { $0.title }
                cont.resume(returning: Array(titles))
            }
        }
    }

    // MARK: - Notes (AppleScript)

    private func fetchNotesCount() async -> Int {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                task.arguments = ["-e", "tell application \"Notes\" to count of notes"]
                let pipe = Pipe()
                task.standardOutput = pipe
                task.standardError = Pipe()
                do {
                    try task.run()
                    task.waitUntilExit()
                    let raw = pipe.fileHandleForReading.readDataToEndOfFile()
                    let str = String(data: raw, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? "0"
                    cont.resume(returning: Int(str) ?? 0)
                } catch {
                    cont.resume(returning: 0)
                }
            }
        }
    }

    // MARK: - Idle time

    private func idleSeconds() -> Int {
        // Minimum of mouse and keyboard idle — user is "active" if either moved recently
        let mouse = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .mouseMoved)
        let key   = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
        return Int(min(mouse, key))
    }
}
```

- [ ] **Step 2: Build**

```bash
swift build 2>&1
```
Expected: build succeeds.

- [ ] **Step 3: Commit**

```bash
git add Sources/CoompanionAI/ContextGatherer.swift
git commit -m "feat: add ContextGatherer — EventKit + Notes + idle time"
```

---

## Task 4: OllamaPlanner

**Files:**
- Create: `Sources/CoompanionAI/OllamaPlanner.swift`
- Create: `Tests/CoompanionTests/OllamaPlannerTests.swift`
- Modify: `Tests/CoompanionTests/main.swift`

- [ ] **Step 1: Write failing tests**

Create `Tests/CoompanionTests/OllamaPlannerTests.swift`:

```swift
import Foundation
import CoompanionAI

func runOllamaPlannerTests(_ t: TestRunner) {
    t.test("parsePlan_decodesValidOllamaResponse") {
        // Ollama wraps plan JSON as a string inside message.content
        let contentJSON = #"{"plan":[{"offset_s":0,"action":"walk"},{"offset_s":30,"action":"sit","bubble":"Standup in 5!","sound":"meow"}],"reasoning":"test"}"#
        let escaped = contentJSON.replacingOccurrences(of: "\"", with: "\\\"")
        let raw = """
        {"message":{"role":"assistant","content":"\(escaped)"}}
        """.data(using: .utf8)!

        guard let plan = try? OllamaPlanner.parsePlan(from: raw) else {
            t.expect(false, "parsePlan returned nil"); return
        }
        t.expectEqual(plan.steps.count, 2)
        t.expectEqual(plan.steps[0].action, "walk")
        t.expectEqual(plan.steps[1].bubble, "Standup in 5!")
    }

    t.test("parsePlan_returnsNilForGarbage") {
        let bad = "not json".data(using: .utf8)!
        let plan = try? OllamaPlanner.parsePlan(from: bad)
        t.expect(plan == nil, "expected nil for malformed data")
    }

    t.test("parsePlan_clampsPlanTo130sMax") {
        let contentJSON = #"{"plan":[{"offset_s":0,"action":"idle"},{"offset_s":200,"action":"walk"},{"offset_s":90,"action":"sit"}]}"#
        let escaped = contentJSON.replacingOccurrences(of: "\"", with: "\\\"")
        let raw = """
        {"message":{"role":"assistant","content":"\(escaped)"}}
        """.data(using: .utf8)!

        guard let plan = try? OllamaPlanner.parsePlan(from: raw) else {
            t.expect(false, "parsePlan returned nil"); return
        }
        t.expect(plan.steps.allSatisfy { $0.offsetSeconds <= 130 },
                 "steps exceed 130 s cap: \(plan.steps.map(\.offsetSeconds))")
        // The 200s step is dropped; 0 and 90 remain
        t.expectEqual(plan.steps.count, 2)
    }

    t.test("parsePlan_returnsNilWhenContentIsNotJSON") {
        let contentEscaped = "sure here is a plan for you"
        let raw = """
        {"message":{"role":"assistant","content":"\(contentEscaped)"}}
        """.data(using: .utf8)!
        let plan = try? OllamaPlanner.parsePlan(from: raw)
        t.expect(plan == nil, "expected nil when content is not JSON")
    }
}
```

- [ ] **Step 2: Run to confirm compile failure**

```bash
swift run CoompanionTests 2>&1 | head -20
```
Expected: compile error — `OllamaPlanner` not defined.

- [ ] **Step 3: Create `Sources/CoompanionAI/OllamaPlanner.swift`**

```swift
import Foundation
import CoompanionCore

/// Drives Ollama calls: a 120 s heartbeat + a 60 s urgent-event poll.
/// `parsePlan(from:)` is public+static so tests can call it directly.
@MainActor
public final class OllamaPlanner {

    // MARK: - Configuration

    public static let endpoint       = URL(string: "http://localhost:11434/api/chat")!
    public static let model          = "gemma4:12b"
    public static let heartbeatInterval:     TimeInterval = 120
    public static let urgentPollInterval:    TimeInterval = 60
    public static let urgentThresholdMinutes             = 15
    public static let urgentDebounceInterval: TimeInterval = 30
    public static let requestTimeout:        TimeInterval = 8

    // MARK: - Callbacks

    public var onPlan: ((BehaviorPlan) -> Void)?
    public var onFallback: (() -> Void)?

    // MARK: - Private state

    private let gatherer = ContextGatherer()
    private let store    = EKEventStore()
    private var heartbeatTask:    Task<Void, Never>?
    private var urgentWatchTask:  Task<Void, Never>?
    private var lastUrgentCall:   Date = .distantPast
    private var getCurrentState:  (() -> PetState)?

    public init() {}

    // MARK: - Lifecycle

    public func start(currentState: @escaping () -> PetState) {
        getCurrentState = currentState
        scheduleHeartbeat()
        scheduleUrgentWatch()
    }

    public func stop() {
        heartbeatTask?.cancel();   heartbeatTask   = nil
        urgentWatchTask?.cancel(); urgentWatchTask = nil
    }

    // MARK: - Scheduling

    private func scheduleHeartbeat() {
        heartbeatTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.requestPlan(trigger: .heartbeat)
                try? await Task.sleep(for: .seconds(Self.heartbeatInterval))
            }
        }
    }

    private func scheduleUrgentWatch() {
        urgentWatchTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.urgentPollInterval))
                guard Date().timeIntervalSince(self.lastUrgentCall) > Self.urgentDebounceInterval
                else { continue }
                guard await self.hasUpcomingUrgentEvent() else { continue }
                await self.requestPlan(trigger: .urgentEvent)
            }
        }
    }

    private func hasUpcomingUrgentEvent() async -> Bool {
        guard (try? await store.requestFullAccessToEvents()) == true else { return false }
        let now    = Date()
        let window = Calendar.current.date(byAdding: .minute,
                                           value: Self.urgentThresholdMinutes, to: now)!
        let pred = store.predicateForEvents(withStart: now, end: window, calendars: nil)
        return !store.events(matching: pred).isEmpty
    }

    // MARK: - LLM call

    private func requestPlan(trigger: MiniContext.Trigger) async {
        let state   = getCurrentState?() ?? .idle
        let context = await gatherer.gather(currentState: state, trigger: trigger)
        if trigger == .urgentEvent { lastUrgentCall = Date() }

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
            data: (try? JSONEncoder.mini.encode(context)) ?? Data(), encoding: .utf8) ?? "{}"

        let system = """
        You are Mini's behavior planner. Given the user's context, plan Mini the cat's \
        behaviors for the next 120 seconds. Reply with ONLY valid JSON, no commentary:
        {"plan":[{"offset_s":0,"action":"walk"},{"offset_s":30,"action":"sit","bubble":"Meeting in 5!","sound":"meow"}],"reasoning":"brief reason"}
        Rules:
        - Valid actions: idle, walk, sit, sleep, groom, meow
        - Valid sounds: meow, purr, chirp, startle
        - bubble and sound are optional; add bubble only when informing the user matters
        - offset_s must be 0–130; cover the full 120 seconds
        - If a calendar event is < 15 min away, include a bubble step with the event title
        """
        let body: [String: Any] = [
            "model": Self.model,
            "messages": [
                ["role": "system",  "content": system],
                ["role": "user",    "content": contextJSON]
            ],
            "format": "json",
            "stream": false
        ]
        var req = URLRequest(url: Self.endpoint, timeoutInterval: Self.requestTimeout)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    // MARK: - Parsing (public for tests)

    private struct OllamaResponse: Decodable {
        struct Message: Decodable { let content: String }
        let message: Message
    }

    /// Parses an Ollama `/api/chat` response body into a `BehaviorPlan`.
    /// Returns nil on any parse failure so callers can fall back gracefully.
    public static func parsePlan(from data: Data) throws -> BehaviorPlan? {
        guard let wrapper = try? JSONDecoder.mini.decode(OllamaResponse.self, from: data),
              let contentData = wrapper.message.content.data(using: .utf8),
              let plan = try? JSONDecoder.mini.decode(BehaviorPlan.self, from: contentData)
        else { return nil }

        // Drop steps beyond the 130 s cap
        let capped = plan.steps.filter { $0.offsetSeconds <= 130 }
        return BehaviorPlan(steps: capped, reasoning: plan.reasoning)
    }
}

// MARK: - BehaviorPlan memberwise init (needed for capping in parsePlan)

public extension BehaviorPlan {
    init(steps: [PlanStep], reasoning: String?) {
        self.steps     = steps
        self.reasoning = reasoning
    }
}
```

**Note:** Add `import EventKit` at the top of `OllamaPlanner.swift` (already present in the snippet above via the `store` property).

- [ ] **Step 4: Register in `Tests/CoompanionTests/main.swift`**

Add before `t.finish()`:
```swift
runOllamaPlannerTests(t)
```

- [ ] **Step 5: Run tests**

```bash
swift run CoompanionTests 2>&1
```
Expected: all `OllamaPlanner` tests pass. Full suite green.

- [ ] **Step 6: Commit**

```bash
git add Sources/CoompanionAI/OllamaPlanner.swift \
        Tests/CoompanionTests/OllamaPlannerTests.swift \
        Tests/CoompanionTests/main.swift
git commit -m "feat: add OllamaPlanner — heartbeat + urgent poll + Ollama HTTP"
```

---

## Task 5: AIController

**Files:**
- Create: `Sources/Coompanion/AI/AIController.swift`

- [ ] **Step 1: Create `Sources/Coompanion/AI/AIController.swift`**

```swift
import Foundation
import CoompanionCore
import CoompanionAI

/// Drop-in replacement for LocalController.
/// Mode: executingPlan → ScriptQueue drives commands.
/// Mode: fallbackDice → BehaviorBrain.tick() every 2.5 s.
/// InputEvents always go to BehaviorBrain.handle() regardless of mode.
@MainActor
final class AIController {
    var onCommands: (([Command]) -> Void)?
    var onBubble:   ((String)   -> Void)?

    private let brain:   BehaviorBrain
    private let queue  = ScriptQueue()
    private let planner = OllamaPlanner()
    private var tickTimer: Timer?
    private var mode: Mode = .fallbackDice

    private enum Mode { case executingPlan, fallbackDice }

    init(brain: BehaviorBrain) {
        self.brain = brain
    }

    // MARK: - Lifecycle

    func start() {
        queue.onCommands  = { [weak self] cmds in self?.emit(cmds) }
        queue.onBubble    = { [weak self] text in self?.onBubble?(text) }
        queue.onExhausted = { [weak self] in self?.enterFallback() }

        planner.onPlan     = { [weak self] plan in self?.receivePlan(plan) }
        planner.onFallback = { [weak self] in self?.enterFallback() }
        planner.start(currentState: { [weak self] in self?.brain.state ?? .idle })

        startFallbackTimer()
    }

    func pause() {
        stopFallbackTimer()
        planner.stop()
        queue.cancel()
    }

    func resume() {
        planner.start(currentState: { [weak self] in self?.brain.state ?? .idle })
        if mode == .fallbackDice { startFallbackTimer() }
    }

    func handle(_ event: InputEvent) {
        emit(brain.handle(event))
    }

    // MARK: - Private

    private func receivePlan(_ plan: BehaviorPlan) {
        mode = .executingPlan
        stopFallbackTimer()
        queue.load(plan)
    }

    private func enterFallback() {
        mode = .fallbackDice
        startFallbackTimer()
    }

    private func startFallbackTimer() {
        guard tickTimer == nil else { return }
        tickTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.fallbackTick() }
        }
    }

    private func stopFallbackTimer() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    private func fallbackTick() {
        guard mode == .fallbackDice else { return }
        emit(brain.tick())
    }

    private func emit(_ commands: [Command]) {
        guard !commands.isEmpty else { return }
        onCommands?(commands)
    }
}
```

- [ ] **Step 2: Build**

```bash
swift build 2>&1
```
Expected: build succeeds.

- [ ] **Step 3: Commit**

```bash
git add Sources/Coompanion/AI/AIController.swift
git commit -m "feat: add AIController — plan executor + fallback dice bridge"
```

---

## Task 6: BubbleOverlay

**Files:**
- Create: `Sources/Coompanion/AI/BubbleOverlay.swift`

- [ ] **Step 1: Create `Sources/Coompanion/AI/BubbleOverlay.swift`**

```swift
import AppKit

/// Non-activating floating NSPanel that shows a speech bubble near Mini's window.
/// A new call to show() replaces any current bubble. Auto-dismisses after 6 seconds.
@MainActor
final class BubbleOverlay {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(text: String, near sourceWindow: NSWindow) {
        dismiss()

        let label = NSTextField(wrappingLabelWithString: text)
        label.font            = .systemFont(ofSize: 12, weight: .medium)
        label.textColor       = .labelColor
        label.backgroundColor = .clear
        label.isBordered      = false
        label.sizeToFit()

        let padding: CGFloat = 10
        let labelWidth  = min(label.frame.width, 200 - padding * 2)
        let contentSize = NSSize(
            width:  labelWidth + padding * 2,
            height: label.frame.height + padding * 2
        )
        label.frame = NSRect(x: padding, y: padding,
                             width: labelWidth, height: label.frame.height)

        let bg = NSView(frame: NSRect(origin: .zero, size: contentSize))
        bg.wantsLayer              = true
        bg.layer?.backgroundColor  = NSColor.windowBackgroundColor.cgColor
        bg.layer?.cornerRadius     = 8
        bg.layer?.borderWidth      = 0.5
        bg.layer?.borderColor      = NSColor.separatorColor.cgColor
        bg.addSubview(label)

        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask:   [.borderless, .nonactivatingPanel],
            backing:     .buffered,
            defer:       false
        )
        p.level              = .floating
        p.isOpaque           = false
        p.backgroundColor    = .clear
        p.contentView        = bg
        p.hasShadow          = true
        p.ignoresMouseEvents = true

        // 16 pt above Mini's window, centered horizontally
        let src = sourceWindow.frame
        p.setFrameOrigin(NSPoint(x: src.midX - contentSize.width / 2,
                                 y: src.maxY + 16))
        p.orderFront(nil)
        panel = p

        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.dismiss() }
        }
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
```

- [ ] **Step 2: Build**

```bash
swift build 2>&1
```
Expected: build succeeds.

- [ ] **Step 3: Commit**

```bash
git add Sources/Coompanion/AI/BubbleOverlay.swift
git commit -m "feat: add BubbleOverlay — floating speech bubble near Mini"
```

---

## Task 7: Entitlements + build-app.sh codesign

**Files:**
- Create: `Sources/Coompanion/Resources/Coompanion.entitlements`
- Modify: `scripts/build-app.sh`

- [ ] **Step 1: Create entitlements file**

Create `Sources/Coompanion/Resources/Coompanion.entitlements`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <!-- No sandbox: Mini reads local Ollama and runs osascript -->
    <key>com.apple.security.app-sandbox</key>
    <false/>
    <key>com.apple.security.personal-information.calendars</key>
    <true/>
    <key>com.apple.security.personal-information.reminders</key>
    <true/>
    <!-- osascript → Notes.app -->
    <key>com.apple.security.automation.apple-events</key>
    <true/>
    <!-- localhost:11434 Ollama -->
    <key>com.apple.security.network.client</key>
    <true/>
</dict>
</plist>
```

- [ ] **Step 2: Add codesign to `scripts/build-app.sh`**

The current `build-app.sh` ends with `echo "Built $APP"`. Add the codesign step before that line:

```bash
# Existing file ends with:
echo "Built $APP"
```

Insert before `echo "Built $APP"`:
```bash
ENTITLEMENTS="$(dirname "$0")/../Sources/Coompanion/Resources/Coompanion.entitlements"
codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP"
```

The final lines of the file should be:
```bash
ENTITLEMENTS="$(dirname "$0")/../Sources/Coompanion/Resources/Coompanion.entitlements"
codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP"
echo "Built $APP"
```

- [ ] **Step 3: Test build-app.sh**

```bash
scripts/build-app.sh 2>&1
```
Expected: builds + signs `Coompanion.app`. No errors.

Verify entitlements applied:
```bash
codesign -d --entitlements - Coompanion.app 2>&1
```
Expected: output contains `com.apple.security.personal-information.calendars`.

- [ ] **Step 4: Commit**

```bash
git add Sources/Coompanion/Resources/Coompanion.entitlements scripts/build-app.sh
git commit -m "feat: add entitlements for Calendar, Reminders, automation, network"
```

---

## Task 8: Wire AIController into AppCoordinator

**Files:**
- Modify: `Sources/Coompanion/AppCoordinator.swift`

- [ ] **Step 1: Replace `LocalController` property with `AIController` + `BubbleOverlay`**

In `AppCoordinator.swift`, change:
```swift
private var controller: LocalController!
```
to:
```swift
private var controller: AIController!
private var bubble: BubbleOverlay!
```

- [ ] **Step 2: Replace controller initialization in `applicationDidFinishLaunching`**

Find:
```swift
controller = LocalController(brain: brain)
controller.onCommands = { [weak self] commands in
    MainActor.assumeIsolated { self?.apply(commands) }
}
```

Replace with:
```swift
bubble     = BubbleOverlay()
controller = AIController(brain: brain)
controller.onCommands = { [weak self] commands in
    MainActor.assumeIsolated { self?.apply(commands) }
}
controller.onBubble = { [weak self] text in
    MainActor.assumeIsolated {
        guard let self else { return }
        self.bubble.show(text: text, near: self.window)
    }
}
```

- [ ] **Step 3: Build**

```bash
swift build 2>&1
```
Expected: clean build, no errors, no warnings about `LocalController` being unused.

- [ ] **Step 4: Run test suite**

```bash
swift run CoompanionTests 2>&1
```
Expected: all tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/Coompanion/AppCoordinator.swift
git commit -m "feat: wire AIController + BubbleOverlay into AppCoordinator"
```

---

## Task 9: Smoke test with live Ollama

- [ ] **Step 1: Confirm Ollama is running with the right model**

```bash
ollama list
```
Expected: `gemma4:12b` in the list.

```bash
curl -s http://localhost:11434/api/chat -d '{
  "model":"gemma4:12b",
  "messages":[{"role":"user","content":"reply only: {\"ok\":true}"}],
  "format":"json","stream":false
}' | python3 -m json.tool
```
Expected: JSON response within 8 seconds.

- [ ] **Step 2: Temporarily shorten heartbeat to 10 s for fast verification**

In `Sources/CoompanionAI/OllamaPlanner.swift`, change:
```swift
public static let heartbeatInterval: TimeInterval = 120
```
to:
```swift
public static let heartbeatInterval: TimeInterval = 10
```

- [ ] **Step 3: Build app and launch**

```bash
scripts/build-app.sh && open Coompanion.app
```

Watch the system console or `Console.app` filtered to "Coompanion". Within ~15 s:
- macOS will prompt for Calendar access — grant it
- Mini should change behavior (walk, sit, etc. driven by Ollama plan)

- [ ] **Step 4: Verify offline fallback**

Stop Ollama:
```bash
pkill ollama || true
```

Mini should continue behaving normally (fallback dice rolls). No freeze, no crash.

Restart Ollama and verify it reconnects on next heartbeat:
```bash
ollama serve &
```

- [ ] **Step 5: Verify bubble**

Create a calendar event 10 minutes from now in Apple Calendar. Within the next urgent-event poll cycle (~60 s), Mini should show a bubble with the event title near her window.

- [ ] **Step 6: Restore heartbeat interval**

```swift
public static let heartbeatInterval: TimeInterval = 120
```

```bash
git add Sources/CoompanionAI/OllamaPlanner.swift
git commit -m "fix: restore heartbeat interval to 120 s after smoke test"
```

- [ ] **Step 7: Build final app**

```bash
swift run CoompanionTests 2>&1   # all green
scripts/build-app.sh             # final signed build
```

---

## Self-review notes

| Spec requirement | Task |
|-----------------|------|
| AIController replaces LocalController | Task 8 |
| 120 s heartbeat | Task 4 (`heartbeatInterval`) |
| 60 s urgent poll, 30 s debounce, 15 min threshold | Task 4 |
| 8 s Ollama timeout | Task 4 (`requestTimeout`) |
| 130 s plan cap | Task 4 (`parsePlan`) |
| ScriptQueue timestamped execution | Task 2 |
| Fallback to BehaviorBrain on exhaustion/failure | Task 5 |
| ContextGatherer: Calendar, Reminders, Notes, idle | Task 3 |
| BubbleOverlay: floating, 6 s dismiss, non-activating | Task 6 |
| Entitlements: Calendar, Reminders, automation, network | Task 7 |
| codesign in build-app.sh | Task 7 |
| AppCoordinator one-line swap | Task 8 |
| Offline fallback chain | Task 5 (`onFallback` → `enterFallback`) |
| Privacy: localhost only | Task 4 (`endpoint = localhost:11434`) |
