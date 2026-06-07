import CoreGraphics

/// Pure-logic state machine. Decides WHAT the cat does; emits Commands.
/// No AppKit. The only stateful brain in the app.
public final class BehaviorBrain {
    public private(set) var state: PetState
    private let config: PersonalityConfig
    private var rng: any RandomNumberGenerator
    private var laserMode = false
    private var lastCursor: CGPoint = .zero

    public init(state: PetState = .idle,
                config: PersonalityConfig = .default,
                rng: any RandomNumberGenerator) {
        self.state = state
        self.config = config
        self.rng = rng
    }

    /// Autonomous step, called by the controller on a timer.
    public func tick() -> [Command] {
        switch state {
        case .dragged, .falling, .chase:
            return []   // these end only via events
        default:
            break
        }
        let cands = TransitionTable.candidates(from: state, config: config)
        let next = TransitionTable.pick(from: cands, using: &rng)
        return transition(to: next)
    }

    /// Event-driven transitions. Always override autonomous behavior.
    public func handle(_ event: InputEvent) -> [Command] {
        switch event {
        case .click:
            return transition(to: .startled) + [.playSound(.startle)]
        case .dragBegan:
            return transition(to: .dragged)
        case .dragEnded:
            return transition(to: .falling)
        case .landed:
            return transition(to: .sit)
        case .laserMode(let on):
            laserMode = on
            return on
                ? transition(to: .chase) + [.playSound(.chirp)]
                : transition(to: .idle)
        case .cursorMoved(let p):
            lastCursor = p
            if laserMode { return [.lookAt(p), .moveTo(x: p.x)] }
            return [.lookAt(p)]
        case .menu(.sleep):
            return transition(to: .sleep)
        case .menu(.comeHere):
            return transition(to: .walk) + [.moveTo(x: lastCursor.x)]
        }
    }

    /// Apply a state change and emit the matching commands (incl. sound).
    func transition(to next: PetState) -> [Command] {
        state = next
        var cmds: [Command] = [.playState(next)]
        switch next {
        case .meow:  cmds.append(.playSound(.meow))
        case .sit:   cmds.append(.playSound(.purr))
        default:     break
        }
        return cmds
    }
}
