import CoompanionCore

func runPersonalityConfigTests(_ t: TestRunner) {
    t.test("defaultsAreMidRange") {
        let c = PersonalityConfig.default
        t.expectEqual(c.energy, 0.5)
        t.expectEqual(c.talkativeness, 0.5)
        t.expectEqual(c.idleTimeout, 8)
    }
}
