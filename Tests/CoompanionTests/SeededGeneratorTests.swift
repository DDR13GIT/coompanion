import CoompanionCore

func runSeededGeneratorTests(_ t: TestRunner) {
    t.test("sameSeedSameSequence") {
        var a = SeededGenerator(seed: 42)
        var b = SeededGenerator(seed: 42)
        let seqA = (0..<5).map { _ in a.next() }
        let seqB = (0..<5).map { _ in b.next() }
        t.expectEqual(seqA, seqB)
    }
    t.test("differentSeedDifferentSequence") {
        var a = SeededGenerator(seed: 1)
        var b = SeededGenerator(seed: 2)
        t.expect(a.next() != b.next())
    }
}
