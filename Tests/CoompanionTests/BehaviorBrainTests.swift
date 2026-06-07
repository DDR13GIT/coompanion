import CoompanionCore
import CoreGraphics

private func makeBrain(seed: UInt64, state: PetState = .idle) -> BehaviorBrain {
    BehaviorBrain(state: state, config: .default, rng: SeededGenerator(seed: seed))
}

func runBehaviorBrainTests(_ t: TestRunner) {
    // Task 6 — autonomous tick
    t.test("tickEmitsPlayStateForNewState") {
        let b = makeBrain(seed: 1)
        let cmds = b.tick()
        t.expect(cmds.contains { if case .playState = $0 { return true } else { return false } })
    }
    t.test("tickIsDeterministic") {
        let b1 = makeBrain(seed: 99)
        let b2 = makeBrain(seed: 99)
        t.expectEqual(b1.tick(), b2.tick())
    }
    t.test("tickDoesNotLeaveDraggedState") {
        let b = makeBrain(seed: 1, state: .dragged)
        _ = b.tick()
        t.expectEqual(b.state, .dragged)
    }
    // Task 7 — event interrupts
    t.test("clickStartlesAndMeows") {
        let b = makeBrain(seed: 1)
        let cmds = b.handle(.click)
        t.expectEqual(b.state, .startled)
        t.expect(cmds.contains(.playSound(.startle)))
    }
    t.test("dragThenDropThenLand") {
        let b = makeBrain(seed: 1)
        _ = b.handle(.dragBegan); t.expectEqual(b.state, .dragged)
        _ = b.handle(.dragEnded); t.expectEqual(b.state, .falling)
        _ = b.handle(.landed);    t.expectEqual(b.state, .sit)
    }
    t.test("laserModeEntersChaseAndChirps") {
        let b = makeBrain(seed: 1)
        let cmds = b.handle(.laserMode(true))
        t.expectEqual(b.state, .chase)
        t.expect(cmds.contains(.playSound(.chirp)))
    }
    t.test("cursorMoveInLaserModeMovesTowardCursor") {
        let b = makeBrain(seed: 1)
        _ = b.handle(.laserMode(true))
        let cmds = b.handle(.cursorMoved(CGPoint(x: 300, y: 0)))
        t.expect(cmds.contains(.moveTo(x: 300)))
        t.expect(cmds.contains(.lookAt(CGPoint(x: 300, y: 0))))
    }
    t.test("cursorMoveWithoutLaserOnlyLooks") {
        let b = makeBrain(seed: 1)
        let cmds = b.handle(.cursorMoved(CGPoint(x: 120, y: 0)))
        t.expectEqual(cmds, [.lookAt(CGPoint(x: 120, y: 0))])
    }
}
