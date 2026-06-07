import Testing
@testable import CoompanionCore

@Test func allStatesPresent() {
    #expect(PetState.allCases.count == 11)
    #expect(PetState(rawValue: "idle") == .idle)
}
