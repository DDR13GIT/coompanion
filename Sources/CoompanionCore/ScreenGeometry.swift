import CoreGraphics

/// Pure geometry for keeping the pet on the floor strip of the main screen.
public enum ScreenGeometry {
    /// The pet's window origin Y sits on the bottom of the visible frame.
    public static func floorY(visibleFrameMinY: CGFloat) -> CGFloat {
        visibleFrameMinY
    }

    public static func clampX(_ x: CGFloat, spriteWidth: CGFloat,
                              screenMinX: CGFloat, screenMaxX: CGFloat) -> CGFloat {
        let maxOrigin = max(screenMinX, screenMaxX - spriteWidth)
        return min(max(x, screenMinX), maxOrigin)
    }

    public static func clampY(_ y: CGFloat, spriteHeight: CGFloat,
                              screenMinY: CGFloat, screenMaxY: CGFloat) -> CGFloat {
        let maxOrigin = max(screenMinY, screenMaxY - spriteHeight)
        return min(max(y, screenMinY), maxOrigin)
    }

    public static func isOffscreen(originX: CGFloat, spriteWidth: CGFloat,
                                   screenMinX: CGFloat, screenMaxX: CGFloat) -> Bool {
        originX + spriteWidth < screenMinX || originX > screenMaxX
    }
}
