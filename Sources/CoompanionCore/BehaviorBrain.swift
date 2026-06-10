import CoreGraphics

/// Pure-logic state machine. Decides WHAT the cat does; emits Commands.
/// No AppKit. The only stateful brain in the app.
public final class BehaviorBrain {
    public private(set) var state: PetState
    private let config: PersonalityConfig
    private var rng: any RandomNumberGenerator
    private var laserMode = false
    private var lastCursor: CGPoint = .zero

    /// Screen-space region (window-center coordinates) the cat may wander to.
    /// Set by the app layer; .zero means "no autonomous roaming targets".
    /// A zero-HEIGHT rect is valid: it pins wandering to a horizontal line.
    public var roamBounds: CGRect = .zero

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
        let enteringWalk = next == .walk && state != .walk
        var cmds = transition(to: next)
        // Fresh destination only when a walk starts; re-picking walk keeps the
        // current heading instead of zigzagging every tick.
        if enteringWalk, let dest = randomRoamPoint() {
            cmds.append(.moveTo(dest))
        }
        return cmds
    }

    private func randomRoamPoint() -> CGPoint? {
        // Width alone gates roaming: the app supplies a zero-height rect to
        // confine the cat to a horizontal walking line (minY == maxY is a
        // valid one-value range below).
        guard roamBounds.width > 0 else { return nil }
        return CGPoint(x: .random(in: roamBounds.minX...roamBounds.maxX, using: &rng),
                       y: .random(in: roamBounds.minY...roamBounds.maxY, using: &rng))
    }

    /// Event-driven transitions. Always override autonomous behavior.
    public func handle(_ event: InputEvent) -> [Command] {
        switch event {
        case .click:
            return transition(to: .startled) + [.playSound(.startle)]
        case .dragBegan:
            return transition(to: .dragged)
        case .dragEnded:
            // The drop point becomes the new roam line (app layer re-anchors
            // roamBounds); the cat settles in place instead of falling.
            return transition(to: .idle)
        case .landed:
            return transition(to: .land)
        case .arrived:
            // Stop the leg cycle once the destination is reached; chase keeps
            // running because the laser target moves continuously.
            return state == .walk ? transition(to: .idle) : []
        case .laserMode(let on):
            laserMode = on
            return on
                ? transition(to: .chase) + [.playSound(.chirp)]
                : transition(to: .idle)
        case .cursorMoved(let p):
            lastCursor = p
            if laserMode { return [.lookAt(p), .moveTo(p)] }
            return [.lookAt(p)]
        case .menu(.sleep):
            return transition(to: .sleep)
        case .menu(.comeHere):
            return transition(to: .walk) + [.moveTo(lastCursor)]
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
