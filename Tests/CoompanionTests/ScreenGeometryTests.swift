import CoompanionCore
import CoreGraphics

func runScreenGeometryTests(_ t: TestRunner) {
    t.test("clampKeepsSpriteOnScreen") {
        t.expectEqual(ScreenGeometry.clampX(-50, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000), 0)
        t.expectEqual(ScreenGeometry.clampX(2000, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000), 872)
        t.expectEqual(ScreenGeometry.clampX(400, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000), 400)
    }
    t.test("offscreenDetection") {
        t.expect(ScreenGeometry.isOffscreen(originX: -200, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000))
        t.expect(ScreenGeometry.isOffscreen(originX: 1100, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000))
        t.expect(!ScreenGeometry.isOffscreen(originX: 400, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000))
    }
}
