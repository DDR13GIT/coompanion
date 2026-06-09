// Composite individual frame PNGs into the mini.png sprite sheet.
//
// Run with:
//   swift Tools/CompositeSheet.swift [framesDir] [outputPath]
//
// Defaults:
//   framesDir  = ./frames
//   outputPath = Sources/Coompanion/Resources/sprites/mini.png
//
// Expects files named frame_00.png ... frame_15.png (00-13 required, 14-15 optional).
// Each input frame is scaled to fit a 64x64 cell (aspect preserved, centered) and
// placed into a 4x4 grid (256x256), row-major, top-left = index 0. Transparent bg.
import AppKit

let frameSize = 64
let cols = 4
let rows = 4
let totalWidth = frameSize * cols   // 256
let totalHeight = frameSize * rows  // 256

let args = CommandLine.arguments
let framesDir = args.count > 1 ? args[1] : "frames"
let outputPath = args.count > 2 ? args[2] : "Sources/Coompanion/Resources/sprites/mini.png"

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
cg.clear(CGRect(x: 0, y: 0, width: totalWidth, height: totalHeight))
cg.interpolationQuality = .high

func loadFrame(_ index: Int) -> CGImage? {
    let name = String(format: "frame_%02d.png", index)
    let url = URL(fileURLWithPath: framesDir).appendingPathComponent(name)
    guard FileManager.default.fileExists(atPath: url.path),
          let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        return nil
    }
    return img
}

// Scale image to fit cell, preserve aspect, center inside cell.
func placedRect(imgW: Int, imgH: Int, cell: CGRect) -> CGRect {
    let scale = min(cell.width / CGFloat(imgW), cell.height / CGFloat(imgH))
    let w = CGFloat(imgW) * scale
    let h = CGFloat(imgH) * scale
    return CGRect(
        x: cell.minX + (cell.width - w) / 2,
        y: cell.minY + (cell.height - h) / 2,
        width: w,
        height: h
    )
}

var placed = 0
var missing: [Int] = []
for i in 0..<(cols * rows) {
    guard let img = loadFrame(i) else {
        if i < 14 { missing.append(i) }   // 14,15 are optional spares
        continue
    }
    let col = i % cols
    let row = i / cols
    // PNG sheet uses top-left origin; CGContext is bottom-left, so flip the row.
    let cgRow = rows - 1 - row
    let cell = CGRect(
        x: CGFloat(col * frameSize),
        y: CGFloat(cgRow * frameSize),
        width: CGFloat(frameSize),
        height: CGFloat(frameSize)
    )
    cg.draw(img, in: placedRect(imgW: img.width, imgH: img.height, cell: cell))
    placed += 1
}

guard let cgImage = cg.makeImage() else { fatalError("Failed to create CGImage") }

let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(
    at: outURL.deletingLastPathComponent(),
    withIntermediateDirectories: true
)
guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, "public.png" as CFString, 1, nil) else {
    fatalError("Failed to create image destination")
}
CGImageDestinationAddImage(dest, cgImage, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("Failed to write PNG") }

print("Wrote \(outputPath) — \(placed) frame(s) placed.")
if !missing.isEmpty {
    let names = missing.map { String(format: "frame_%02d.png", $0) }.joined(separator: ", ")
    print("WARNING missing required frames: \(names) (cells left transparent)")
}
