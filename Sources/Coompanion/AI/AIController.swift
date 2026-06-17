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

    deinit {
        // @MainActor final class is always torn down on the main actor
        MainActor.assumeIsolated {
            tickTimer?.invalidate()
        }
    }
}
