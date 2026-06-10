import CoompanionCore
import CoreGraphics

func runCommandTests(_ t: TestRunner) {
    t.test("commandsAreEquatable") {
        t.expect(Command.playState(.walk) == Command.playState(.walk))
        t.expect(Command.playState(.walk) != Command.playState(.sit))
        t.expectEqual(Command.moveTo(CGPoint(x: 10, y: 20)), Command.moveTo(CGPoint(x: 10, y: 20)))
    }
    t.test("inputEventsAreEquatable") {
        t.expect(InputEvent.click == InputEvent.click)
        t.expect(InputEvent.laserMode(true) != InputEvent.laserMode(false))
    }
}
