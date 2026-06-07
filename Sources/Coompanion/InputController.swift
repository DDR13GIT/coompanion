import AppKit
import CoompanionCore

/// Translates mouse activity into InputEvents and toggles click-through.
final class InputController {
    var onEvent: ((InputEvent) -> Void)?
    private weak var window: NSWindow?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var dragging = false

    init(window: NSWindow) { self.window = window }

    func start() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.cursorMoved()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] e in
            self?.handleLocal(e); return e
        }
    }

    func stop() {
        [globalMonitor, localMonitor].forEach { if let m = $0 { NSEvent.removeMonitor(m) } }
        globalMonitor = nil; localMonitor = nil
    }

    private func cursorMoved() {
        let loc = NSEvent.mouseLocation          // screen coords
        onEvent?(.cursorMoved(loc))
        guard let window else { return }
        window.ignoresMouseEvents = !window.frame.insetBy(dx: 8, dy: 8).contains(loc)
    }

    private func handleLocal(_ e: NSEvent) {
        switch e.type {
        case .leftMouseDown:
            dragging = false
        case .leftMouseDragged:
            if !dragging { dragging = true; onEvent?(.dragBegan) }
            if let window {
                let loc = NSEvent.mouseLocation
                window.setFrameOrigin(NSPoint(x: loc.x - window.frame.width/2,
                                              y: loc.y - window.frame.height/2))
            }
        case .leftMouseUp:
            onEvent?(dragging ? .dragEnded : .click)
            dragging = false
        default: break
        }
    }
}
