import CoompanionCore
import CoreGraphics

func runSpriteSheetSlicerTests(_ t: TestRunner) {
    let sheet = CGSize(width: 256, height: 256)
    let frame = CGSize(width: 64, height: 64)
    t.test("frameZeroIsTopLeftInTextureCoords") {
        let r = SpriteSheetSlicer.frameRect(index: 0, frameSize: frame, sheetSize: sheet)
        t.expectEqual(r.origin.x, 0)
        t.expectEqual(r.origin.y, 0.75)
        t.expectEqual(r.width, 0.25)
        t.expectEqual(r.height, 0.25)
    }
    t.test("frameFiveIsSecondRowSecondColumn") {
        let r = SpriteSheetSlicer.frameRect(index: 5, frameSize: frame, sheetSize: sheet)
        t.expectEqual(r.origin.x, 0.25)
        t.expectEqual(r.origin.y, 0.5)
    }
}
