import CoompanionCore

func runTransitionTableTests(_ t: TestRunner) {
    t.test("idleHasMultipleCandidates") {
        let cands = TransitionTable.candidates(from: .idle, config: .default)
        t.expect(cands.count > 1)
        t.expect(cands.allSatisfy { $0.weight >= 0 })
    }
    t.test("pickIsDeterministicForSeed") {
        let cands = TransitionTable.candidates(from: .idle, config: .default)
        var g1: any RandomNumberGenerator = SeededGenerator(seed: 7)
        var g2: any RandomNumberGenerator = SeededGenerator(seed: 7)
        let a = TransitionTable.pick(from: cands, using: &g1)
        let b = TransitionTable.pick(from: cands, using: &g2)
        t.expectEqual(a, b)
    }
    t.test("highEnergyFavorsWalkOverSleep") {
        let energetic = PersonalityConfig(energy: 1.0)
        let cands = TransitionTable.candidates(from: .idle, config: energetic)
        let walk = cands.first { $0.state == .walk }!.weight
        let sleep = cands.first { $0.state == .sleep }!.weight
        t.expect(walk > sleep)
    }
    t.test("sleepCanOnlyWakeOrKeepSleeping") {
        let cands = TransitionTable.candidates(from: .sleep, config: .default)
        t.expectEqual(Set(cands.map { $0.state }), Set([.sleep, .wake]))
    }
    t.test("transitionalStatesReturnToIdle") {
        for state in [PetState.wake, .land, .startled, .meow] {
            let cands = TransitionTable.candidates(from: state, config: .default)
            t.expectEqual(cands.map { $0.state }, [.idle])
        }
    }
}
