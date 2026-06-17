import AppKit

/// Non-activating floating NSPanel that shows a speech bubble near Mini's window.
/// A new call to show() replaces any current bubble. Auto-dismisses after 6 seconds.
@MainActor
final class BubbleOverlay {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(text: String, near sourceWindow: NSWindow) {
        dismiss()

        let label = NSTextField(wrappingLabelWithString: text)
        label.font            = .systemFont(ofSize: 12, weight: .medium)
        label.textColor       = .labelColor
        label.backgroundColor = .clear
        label.isBordered      = false
        let padding: CGFloat = 10
        let maxLabelWidth = 200 - padding * 2
        label.preferredMaxLayoutWidth = maxLabelWidth
        label.sizeToFit()
        let labelWidth  = min(label.frame.width, maxLabelWidth)
        let labelHeight = label.frame.height

        let contentSize = NSSize(
            width:  labelWidth + padding * 2,
            height: labelHeight + padding * 2
        )
        label.frame = NSRect(x: padding, y: padding, width: labelWidth, height: labelHeight)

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
        p.setFrameOrigin(NSPoint(x: src.midX - contentSize.width / 2,
                                 y: src.maxY + 16))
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
