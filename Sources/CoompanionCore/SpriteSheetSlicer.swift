import CoreGraphics

/// Pure math that maps a frame index in a top-left-origin grid sheet to a
/// normalized rect in SpriteKit's bottom-left-origin texture space.
public enum SpriteSheetSlicer {
    public static func frameRect(index: Int,
                                 frameSize: CGSize,
                                 sheetSize: CGSize) -> CGRect {
        let cols = max(1, Int(sheetSize.width / frameSize.width))
        let rows = max(1, Int(sheetSize.height / frameSize.height))
        let col = index % cols
        let row = (index / cols) % rows
        let nx = frameSize.width / sheetSize.width
        let ny = frameSize.height / sheetSize.height
        let yFromBottom = CGFloat(rows - 1 - row)
        return CGRect(x: CGFloat(col) * nx,
                      y: yFromBottom * ny,
                      width: nx, height: ny)
    }
}
