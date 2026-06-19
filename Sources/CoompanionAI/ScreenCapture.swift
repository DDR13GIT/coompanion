import AppKit
import CoreGraphics
import OSLog

private let logger = Logger(subsystem: "com.mini.coompanion", category: "ScreenCapture")

/// Captures the full screen and returns a base64 JPEG string for Ollama multimodal.
/// Returns nil if Screen Recording permission is not granted or capture fails.
public enum ScreenCapture {
    public static func captureBase64(maxWidth: CGFloat = 768, quality: CGFloat = 0.45) -> String? {
        guard let cgImage = CGWindowListCreateImage(
            .infinite,
            .optionOnScreenOnly,
            kCGNullWindowID,
            .bestResolution
        ) else {
            logger.warning("Screen capture failed — Screen Recording permission not granted?")
            return nil
        }

        let origW = CGFloat(cgImage.width)
        let origH = CGFloat(cgImage.height)
        guard origW > 0 else { return nil }

        let scale   = min(1.0, maxWidth / origW)
        let destSize = NSSize(width: (origW * scale).rounded(), height: (origH * scale).rounded())

        let nsImage = NSImage(cgImage: cgImage, size: destSize)
        guard let tiff   = nsImage.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let jpeg   = bitmap.representation(
                  using: .jpeg,
                  properties: [.compressionFactor: NSNumber(value: Double(quality))])
        else {
            logger.warning("Screen capture JPEG conversion failed")
            return nil
        }

        logger.debug("Screen captured — \(Int(destSize.width))×\(Int(destSize.height)) \(jpeg.count / 1024)KB")
        return jpeg.base64EncodedString()
    }
}
