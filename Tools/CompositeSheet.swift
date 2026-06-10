// Composite individual frame PNGs into the mini.png sprite sheet.
//
// Run with:
//   swift Tools/CompositeSheet.swift [framesDir] [outputPath]
//
// Defaults:
//   framesDir  = ./frames
//   outputPath = Sources/Coompanion/Resources/sprites/mini.png
//
// Takes every "NN-*.png" in framesDir, sorts by the leading frame number, and
// packs them row-major (top-left = index 0) into a 6-column grid. Each frame is
// scaled to fit a 512x512 cell (aspect preserved, centered). Transparent bg.
import AppKit

let cellSize = 512
let cols = 6

let args = CommandLine.arguments
let framesDir = args.count > 1 ? args[1] : "frames"
let outputPath = args.count > 2 ? args[2] : "Sources/Coompanion/Resources/sprites/mini.png"

// Collect NN-*.png frames sorted by their numeric prefix.
let dirURL = URL(fileURLWithPath: framesDir)
let entries = (try? FileManager.default.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: nil)) ?? []
let frames: [(index: Int, url: URL)] = entries
    .filter { $0.pathExtension.lowercased() == "png" }
    .compactMap { url in
        let prefix = url.lastPathComponent.prefix(while: { $0.isNumber })
        guard let n = Int(prefix) else { return nil }
        return (n, url)
    }
    .sorted { $0.index < $1.index }

guard !frames.isEmpty else { fatalError("No NN-*.png frames found in \(framesDir)") }
for (slot, frame) in frames.enumerated() where slot != frame.index {
    fatalError("Frame numbering has a gap or duplicate: expected \(slot), got \(frame.index) (\(frame.url.lastPathComponent))")
}

let rows = (frames.count + cols - 1) / cols
let totalWidth = cellSize * cols
let totalHeight = cellSize * rows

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

for (i, url) in frames {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fatalError("Failed to load \(url.path)")
    }
    let col = i % cols
    let row = i / cols
    // PNG sheet uses top-left origin; CGContext is bottom-left, so flip the row.
    let cgRow = rows - 1 - row
    let cell = CGRect(
        x: CGFloat(col * cellSize),
        y: CGFloat(cgRow * cellSize),
        width: CGFloat(cellSize),
        height: CGFloat(cellSize)
    )
    cg.draw(img, in: placedRect(imgW: img.width, imgH: img.height, cell: cell))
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

print("Wrote \(outputPath) — \(frames.count) frames in a \(cols)x\(rows) grid of \(cellSize)px cells.")
