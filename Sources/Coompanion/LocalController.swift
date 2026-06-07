import Foundation
import CoompanionCore

/// Drives the brain: a timer for autonomous ticks + a path for input events.
/// This is the ONLY unit an AIController would replace.
final class LocalController {
    private let brain: BehaviorBrain
    private var timer: Timer?
    var onCommands: (([Command]) -> Void)?

    init(brain: BehaviorBrain) { self.brain = brain }

    func start(tickInterval: TimeInterval = 2.5) {
        timer = Timer.scheduledTimer(withTimeInterval: tickInterval,
                                     repeats: true) { [weak self] _ in
            guard let self else { return }
            self.onCommands?(self.brain.tick())
        }
    }

    func handle(_ event: InputEvent) {
        onCommands?(brain.handle(event))
    }

    func pause() { timer?.invalidate(); timer = nil }
    func resume() { if timer == nil { start() } }
}
