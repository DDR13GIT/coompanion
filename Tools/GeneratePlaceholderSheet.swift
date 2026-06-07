// Run with: swift Tools/GeneratePlaceholderSheet.swift
// Writes Sources/Coompanion/Resources/sprites/mini.png + manifest.json
import AppKit

let frameSize = 64
let cols = 4
let rows = 4
let totalWidth = frameSize * cols   // 256
let totalHeight = frameSize * rows  // 256

// Use CGContext bitmap directly to avoid NSImage.lockFocus headless issues
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
guard let cg = CGContext(
    data: nil,
    width: totalWidth,
    height: totalHeight,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: bitmapInfo.rawValue
) else {
    fatalError("Failed to create CGContext")
}

// Clear to transparent
cg.clear(CGRect(x: 0, y: 0, width: totalWidth, height: totalHeight))

// Colors in sRGB
let orange = CGColor(colorSpace: colorSpace, components: [0.93, 0.58, 0.27, 1.0])!
let white  = CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 1.0])!
let yellow = CGColor(colorSpace: colorSpace, components: [0.95, 0.78, 0.10, 1.0])!
let black  = CGColor(colorSpace: colorSpace, components: [0.0, 0.0, 0.0, 1.0])!

func fillEllipse(in rect: CGRect, color: CGColor) {
    cg.setFillColor(color)
    cg.fillEllipse(in: rect)
}

func fillRect(_ rect: CGRect, color: CGColor) {
    cg.setFillColor(color)
    cg.fill(rect)
}

func strokeLine(from p1: CGPoint, to p2: CGPoint, color: CGColor, width: CGFloat) {
    cg.setStrokeColor(color)
    cg.setLineWidth(width)
    cg.strokeLineSegments(between: [p1, p2])
}

// Draw a cat frame. CGContext origin is bottom-left.
// cell is in CGContext coordinates (bottom-left origin).
func drawCat(cell: CGRect, tailUp: Bool, eyesClosed: Bool) {
    let body = cell.insetBy(dx: 14, dy: 10)

    // Body base (white oval)
    fillEllipse(in: body, color: white)

    // Orange top half of body
    let topHalf = CGRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2)
    fillEllipse(in: topHalf, color: orange)

    // Ear (left ear as a small triangle via filled path)
    let earPath = CGMutablePath()
    earPath.move(to: CGPoint(x: body.minX + 6, y: body.maxY - 4))
    earPath.addLine(to: CGPoint(x: body.minX + 12, y: body.maxY + 8))
    earPath.addLine(to: CGPoint(x: body.minX + 18, y: body.maxY - 4))
    earPath.closeSubpath()
    cg.setFillColor(orange)
    cg.addPath(earPath)
    cg.fillPath()

    // Right ear
    let earPath2 = CGMutablePath()
    earPath2.move(to: CGPoint(x: body.maxX - 6, y: body.maxY - 4))
    earPath2.addLine(to: CGPoint(x: body.maxX - 12, y: body.maxY + 8))
    earPath2.addLine(to: CGPoint(x: body.maxX - 18, y: body.maxY - 4))
    earPath2.closeSubpath()
    cg.setFillColor(orange)
    cg.addPath(earPath2)
    cg.fillPath()

    // Collar (yellow horizontal line)
    strokeLine(
        from: CGPoint(x: body.minX + 8, y: body.minY + 10),
        to:   CGPoint(x: body.maxX - 8, y: body.minY + 10),
        color: yellow, width: 3
    )

    // Eyes (two small black ovals), skip if eyesClosed
    if !eyesClosed {
        fillEllipse(in: CGRect(x: body.midX - 8, y: body.maxY - 18, width: 5, height: 7), color: black)
        fillEllipse(in: CGRect(x: body.midX + 3, y: body.maxY - 18, width: 5, height: 7), color: black)
    }

    // Tail (thick orange line from lower-right)
    let tailEndY = tailUp ? body.maxY : body.minY + 2
    strokeLine(
        from: CGPoint(x: body.maxX - 6, y: body.minY + 6),
        to:   CGPoint(x: body.maxX + 6, y: tailEndY),
        color: orange, width: 5
    )
}

// Render 4x4 grid of frames
// CGContext origin is bottom-left, so row 0 in manifest = top row visually = high y in CG coords
for i in 0..<(cols * rows) {
    let col = i % cols
    let row = i / cols
    // In the PNG (top-left origin), row 0 is top. In CGContext (bottom-left), row 0 maps to y = (rows-1)*frameSize
    let cgRow = (rows - 1 - row)
    let cell = CGRect(
        x: CGFloat(col * frameSize),
        y: CGFloat(cgRow * frameSize),
        width: CGFloat(frameSize),
        height: CGFloat(frameSize)
    )
    let tailUp = i % 2 == 0
    let eyesClosed = i >= 12
    drawCat(cell: cell, tailUp: tailUp, eyesClosed: eyesClosed)
}

// Write PNG
guard let cgImage = cg.makeImage() else {
    fatalError("Failed to create CGImage")
}

let dir = "Sources/Coompanion/Resources/sprites"
try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

let pngURL = URL(fileURLWithPath: "\(dir)/mini.png")
guard let dest = CGImageDestinationCreateWithURL(pngURL as CFURL, "public.png" as CFString, 1, nil) else {
    fatalError("Failed to create image destination")
}
CGImageDestinationAddImage(dest, cgImage, nil)
guard CGImageDestinationFinalize(dest) else {
    fatalError("Failed to write PNG")
}

let manifest = """
{
  "frameSize": [64, 64],
  "states": {
    "idle":         { "frames": [0,1,0,1], "fps": 3, "loop": true },
    "walk":         { "frames": [2,3,2,3], "fps": 8, "loop": true },
    "sit":          { "frames": [4], "fps": 1, "loop": true },
    "sleep":        { "frames": [12,13], "fps": 1, "loop": true },
    "groom":        { "frames": [5,6,5], "fps": 4, "loop": true },
    "meow":         { "frames": [7,8,7], "fps": 6, "loop": false },
    "lookAtCursor": { "frames": [4], "fps": 1, "loop": true },
    "chase":        { "frames": [2,3,2,3], "fps": 12, "loop": true },
    "startled":     { "frames": [9,10], "fps": 8, "loop": false },
    "dragged":      { "frames": [11], "fps": 1, "loop": true },
    "falling":      { "frames": [11], "fps": 1, "loop": true }
  }
}
"""
try manifest.write(toFile: "\(dir)/manifest.json", atomically: true, encoding: .utf8)
print("Wrote \(dir)/mini.png + manifest.json")
