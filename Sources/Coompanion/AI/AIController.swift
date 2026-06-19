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
        self.planner = OllamaPlanner(soul: SoulLoader.load())
    }

    // MARK: - Lifecycle

    func start() {
        queue.onCommands        = { [weak self] cmds in self?.emit(cmds) }
        queue.onBubble          = { [weak self] text in self?.onBubble?(text) }
        queue.onExhausted       = { [weak self] in self?.enterFallback() }
        queue.onWalkDestination = { [weak self] in self?.randomRoamPoint() }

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
        // BehaviorBrain only appends moveTo on state entry, not on re-tick of same
        // state — catch that here so the cat keeps moving while in walk.
        let cmds = brain.tick()
        let hasWalk   = cmds.contains { if case .playState(.walk) = $0 { return true }; return false }
        let hasMoveTo = cmds.contains { if case .moveTo         = $0 { return true }; return false }
        if hasWalk && !hasMoveTo, let dest = randomRoamPoint() {
            emit(cmds + [.moveTo(dest)])
        } else {
            emit(cmds)
        }
    }

    private func emit(_ commands: [Command]) {
        guard !commands.isEmpty else { return }
        onCommands?(commands)
    }

    /// Random destination biased toward the left or right 25% of the roam area
    /// so the cat always has to cross a meaningful distance.
    private func randomRoamPoint() -> CGPoint? {
        let b = brain.roamBounds
        guard b.width > 0 else { return nil }
        let quarter = b.width * 0.25
        let x: CGFloat = Bool.random()
            ? CGFloat.random(in: b.minX ... b.minX + quarter)
            : CGFloat.random(in: b.maxX - quarter ... b.maxX)
        let y = b.minY == b.maxY ? b.minY : CGFloat.random(in: b.minY ... b.maxY)
        logger.debug("Roam dest: (\(x, privacy: .public), \(y, privacy: .public)) bounds w=\(b.width, privacy: .public)")
        return CGPoint(x: x, y: y)
    }

    deinit {
        MainActor.assumeIsolated { tickTimer?.invalidate() }
    }
}
