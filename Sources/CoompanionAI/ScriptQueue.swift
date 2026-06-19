import CoreGraphics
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
    /// Called when a walk step fires; return a destination or nil to skip moveTo.
    public var onWalkDestination: (() -> CGPoint?)?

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
            if state == .walk, let dest = onWalkDestination?() {
                commands.append(.moveTo(dest))
            }
        }
        if let soundRaw = step.sound, let sound = SoundCategory(rawValue: soundRaw) {
            commands.append(.playSound(sound))
        }
        if !commands.isEmpty { onCommands?(commands) }
        if let bubble = step.bubble { onBubble?(bubble) }

        scheduleNext()
    }
}
