import AppKit

/// A borderless, transparent, always-on-top window that *is* the cat.
final class PetWindow: NSWindow {
    init(size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar              // above normal app windows
        ignoresMouseEvents = true       // click-through by default
        collectionBehavior = [.canJoinAllSpaces, .stationary,
                              .ignoresCycle, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }   // accept mouse when interactive
    override var canBecomeMain: Bool { false }
}
