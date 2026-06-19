import AppKit

/// Non-activating floating NSPanel that shows a speech bubble near Mini's window.
/// A new call to show() replaces any current bubble. Auto-dismisses after 6 seconds.
@MainActor
final class BubbleOverlay {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(text: String, near sourceWindow: NSWindow) {
        dismiss()

        let bubbleText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayText = bubbleText.isEmpty ? "mrrp." : bubbleText
        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let padding = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        let minLabelWidth: CGFloat = 150
        let maxLabelWidth: CGFloat = 320

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 1.5

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph
        ]
        let measured = (displayText as NSString).boundingRect(
            with: NSSize(width: maxLabelWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
        let labelWidth = min(maxLabelWidth, max(minLabelWidth, ceil(measured.width)))
        let labelHeight = ceil((displayText as NSString).boundingRect(
            with: NSSize(width: labelWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        ).height)

        let label = NSTextField(wrappingLabelWithString: displayText)
        label.attributedStringValue = NSAttributedString(string: displayText, attributes: attributes)
        label.font            = font
        label.textColor       = .labelColor
        label.backgroundColor = .clear
        label.isBordered      = false
        label.lineBreakMode   = .byWordWrapping
        label.preferredMaxLayoutWidth = labelWidth

        let contentSize = NSSize(
            width:  labelWidth + padding.left + padding.right,
            height: labelHeight + padding.top + padding.bottom
        )
        label.frame = NSRect(
            x: padding.left,
            y: padding.bottom,
            width: labelWidth,
            height: labelHeight
        )

        let bg = NSView(frame: NSRect(origin: .zero, size: contentSize))
        bg.wantsLayer              = true
        bg.layer?.backgroundColor  = NSColor.windowBackgroundColor.cgColor
        bg.layer?.cornerRadius     = 8
        bg.layer?.borderWidth      = 0.5
        bg.layer?.borderColor      = NSColor.separatorColor.cgColor
        bg.addSubview(label)

        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask:   [.borderless, .nonactivatingPanel],
            backing:     .buffered,
            defer:       false
        )
        p.level              = .floating
        p.isOpaque           = false
        p.backgroundColor    = .clear
        p.contentView        = bg
        p.hasShadow          = true
        p.ignoresMouseEvents = true

        // 16 pt above Mini's window, centered horizontally
        let src = sourceWindow.frame
        let visibleFrame = sourceWindow.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
        var origin = NSPoint(x: src.midX - contentSize.width / 2, y: src.maxY + 16)
        if let visibleFrame {
            origin.x = min(max(origin.x, visibleFrame.minX + 8), visibleFrame.maxX - contentSize.width - 8)
            if origin.y + contentSize.height > visibleFrame.maxY - 8 {
                origin.y = src.minY - contentSize.height - 16
            }
            origin.y = min(max(origin.y, visibleFrame.minY + 8), visibleFrame.maxY - contentSize.height - 8)
        }
        p.setFrameOrigin(origin)
        p.orderFront(nil)
        panel = p

        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.dismiss() }
        }
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
