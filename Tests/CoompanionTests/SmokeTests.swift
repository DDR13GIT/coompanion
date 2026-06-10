import CoompanionCore

func runSmokeTests(_ t: TestRunner) {
    t.test("allStatesPresent") {
        t.expectEqual(PetState.allCases.count, 13)
        t.expectEqual(PetState(rawValue: "idle"), .idle)
    }
}
