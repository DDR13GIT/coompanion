import Foundation
import OSLog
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

    private let logger  = Logger(subsystem: "com.mini.coompanion", category: "AIController")
    private let brain:  BehaviorBrain
    private let queue   = ScriptQueue()
    private let planner: OllamaPlanner
    private var tickTimer: Timer?
    private var mode: Mode = .fallbackDice

    private enum Mode { case executingPlan, fallbackDice }

    init(brain: BehaviorBrain) {
        self.brain = brain
        let soul = SoulLoader.load()
        self.planner = OllamaPlanner(soul: soul)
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
        logger.info("Plan received — \(plan.steps.count) steps, switching to executingPlan mode")
        mode = .executingPlan
        stopFallbackTimer()
        queue.load(plan)
    }

    private func enterFallback() {
        logger.info("Entering fallback dice mode")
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
        var out = commands
        // ScriptQueue only emits playState — walk needs a destination or the cat animates in place
        let hasWalk = commands.contains { if case .playState(.walk) = $0 { return true }; return false }
        let hasMoveTo = commands.contains { if case .moveTo = $0 { return true }; return false }
        if hasWalk && !hasMoveTo, let dest = randomRoamPoint() {
            logger.debug("Walk without moveTo — appending dest \(dest.x, privacy: .public),\(dest.y, privacy: .public)")
            out.append(.moveTo(dest))
        }
        onCommands?(out)
    }

    private func randomRoamPoint() -> CGPoint? {
        let b = brain.roamBounds
        guard b.width > 0 else { return nil }
        return CGPoint(x: CGFloat.random(in: b.minX...b.maxX),
                       y: CGFloat.random(in: b.minY...b.maxY))
    }

    deinit {
        // @MainActor final class is always torn down on the main actor
        MainActor.assumeIsolated {
            tickTimer?.invalidate()
        }
    }
}
