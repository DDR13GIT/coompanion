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
    t.test("dragThenDropSettlesInPlace") {
        let b = makeBrain(seed: 1)
        _ = b.handle(.dragBegan); t.expectEqual(b.state, .dragged)
        _ = b.handle(.dragEnded); t.expectEqual(b.state, .idle)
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
        let cmds = b.handle(.cursorMoved(CGPoint(x: 300, y: 40)))
        t.expect(cmds.contains(.moveTo(CGPoint(x: 300, y: 40))))
        t.expect(cmds.contains(.lookAt(CGPoint(x: 300, y: 40))))
    }
    t.test("cursorMoveWithoutLaserOnlyLooks") {
        let b = makeBrain(seed: 1)
        let cmds = b.handle(.cursorMoved(CGPoint(x: 120, y: 0)))
        t.expectEqual(cmds, [.lookAt(CGPoint(x: 120, y: 0))])
    }
    t.test("autonomousWalkGetsRoamDestination") {
        // Tick until a walk transition happens; it must carry a moveTo inside bounds.
        let b = makeBrain(seed: 3)
        b.roamBounds = CGRect(x: 0, y: 0, width: 800, height: 600)
        for _ in 0..<50 {
            let cmds = b.tick()
            guard b.state == .walk else { continue }
            let dest = cmds.compactMap { if case .moveTo(let p) = $0 { return p } else { return nil } }.first
            t.expect(dest != nil)
            if let d = dest {
                t.expect(d.x >= 0 && d.x <= 800 && d.y >= 0 && d.y <= 600)
            }
            return
        }
        t.expect(false)   // never walked in 50 ticks — table weights broken
    }
    t.test("autonomousWalkOnZeroHeightRoamLineGetsDestination") {
        // The app pins the cat to a horizontal line: roamBounds is a
        // zero-height rect. Walk transitions must still carry a moveTo on it.
        let b = makeBrain(seed: 3)
        b.roamBounds = CGRect(x: 100, y: 250, width: 600, height: 0)
        for _ in 0..<50 {
            let cmds = b.tick()
            guard b.state == .walk else { continue }
            let dest = cmds.compactMap { if case .moveTo(let p) = $0 { return p } else { return nil } }.first
            t.expect(dest != nil)
            if let d = dest {
                t.expect(d.x >= 100 && d.x <= 700)
                t.expectEqual(d.y, 250)
            }
            return
        }
        t.expect(false)   // never walked in 50 ticks
    }
    t.test("arrivedStopsWalkButNotChase") {
        let b = makeBrain(seed: 1, state: .walk)
        _ = b.handle(.arrived)
        t.expectEqual(b.state, .idle)
        let c = makeBrain(seed: 1, state: .chase)
        _ = c.handle(.arrived)
        t.expectEqual(c.state, .chase)
    }
}
