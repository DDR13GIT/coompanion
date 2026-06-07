/// Tunable knobs that bias autonomous behavior. These ARE the personality.
public struct PersonalityConfig: Equatable, Sendable {
    public var energy: Double         // 0..1: biases walk/chase up, sleep down
    public var clinginess: Double     // 0..1: reaction strength to cursor
    public var talkativeness: Double  // 0..1: meow frequency
    public var idleTimeout: Double    // seconds before boredom

    public init(energy: Double = 0.5, clinginess: Double = 0.5,
                talkativeness: Double = 0.5, idleTimeout: Double = 8) {
        self.energy = energy
        self.clinginess = clinginess
        self.talkativeness = talkativeness
        self.idleTimeout = idleTimeout
    }

    public static let `default` = PersonalityConfig()
}
