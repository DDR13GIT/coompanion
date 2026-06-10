public struct WeightedState: Equatable, Sendable {
    public let state: PetState
    public let weight: Double
    public init(state: PetState, weight: Double) {
        self.state = state; self.weight = weight
    }
}

public enum TransitionTable {
    /// Allowed next-states + weights for autonomous transitions.
    /// Event-driven states (chase/dragged/falling/startled) stay put under tick.
    public static func candidates(from state: PetState,
                                  config: PersonalityConfig) -> [WeightedState] {
        switch state {
        case .idle:
            return [
                .init(state: .sit,   weight: 0.35),
                .init(state: .walk,  weight: 0.12 + config.energy * 0.10),
                .init(state: .groom, weight: 0.18),
                .init(state: .sleep, weight: 0.10 * (1 - config.energy)),
                .init(state: .meow,  weight: 0.08 * config.talkativeness),
                .init(state: .idle,  weight: 0.15),
            ]
        case .walk:
            return [
                .init(state: .idle, weight: 0.55),
                .init(state: .walk, weight: 0.15),
                .init(state: .sit,  weight: 0.30),
            ]
        case .sit:
            return [
                .init(state: .idle,  weight: 0.40),
                .init(state: .groom, weight: 0.20),
                .init(state: .sleep, weight: 0.20 * (1 - config.energy)),
                .init(state: .sit,   weight: 0.20),
            ]
        case .sleep:
            return [
                .init(state: .sleep, weight: 0.80),
                .init(state: .wake,  weight: 0.20),
            ]
        case .groom:
            return [
                .init(state: .idle, weight: 0.60),
                .init(state: .sit,  weight: 0.40),
            ]
        case .meow, .lookAtCursor, .startled, .wake, .land:
            return [.init(state: .idle, weight: 1.0)]
        case .chase, .dragged, .falling:
            return [.init(state: state, weight: 1.0)]
        }
    }

    /// Weighted random choice. Deterministic for a given generator state.
    public static func pick(from candidates: [WeightedState],
                            using rng: inout any RandomNumberGenerator) -> PetState {
        let total = candidates.reduce(0.0) { $0 + max(0, $1.weight) }
        guard total > 0 else { return candidates.first?.state ?? .idle }
        var roll = Double.random(in: 0..<total, using: &rng)
        for c in candidates {
            roll -= max(0, c.weight)
            if roll < 0 { return c.state }
        }
        return candidates.last!.state
    }
}
