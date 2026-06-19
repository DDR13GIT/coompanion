import AppKit
import SpriteKit
import CoompanionCore

/// Assembles the window, scene, brain, input and audio into a running app,
/// and drives walking from a 60fps display timer.
@MainActor
final class AppCoordinator: NSObject, NSApplicationDelegate {
    private let windowSize = NSSize(width: 128, height: 128)
    private var window: PetWindow!
    private var scene: PetScene!
    private var input: InputController!
    private var controller: AIController!
    private var bubble: BubbleOverlay!
    private var audio: AudioPlayer!
    private var statusItem: NSStatusItem!
    private var brain: BehaviorBrain!
    private var precise = CGPoint.zero      // subpixel origin accumulator (window snaps to int px)
    private var roamY: CGFloat = 0          // window-center Y of the walking line (set by drag-drop)
    private var displayTimer: Timer?
    private weak var laserItem: NSMenuItem?
    private var laserOn = false

    func applicationDidFinishLaunching(_ note: Notification) {
        // Bundle.module.resourceURL already points at the copied Resources dir,
        // so resolve sprites/ and sounds/ directly under it (no extra Resources/).
        let resources = Bundle.module.resourceURL!
        let spritesDir = resources.appendingPathComponent("sprites")
        let soundsDir  = resources.appendingPathComponent("sounds")

        // Manifest + sheet + sounds all prefer the user override folder
        // (~/Library/Application Support/Coompanion/...) so real art/sounds can be
        // dropped in WITHOUT rebuilding; fall back to the bundled defaults.
        let manifest = try? AnimationLibrary.loadManifest(
            userURL: userOverride("sprites/manifest.json"),
            bundledURL: spritesDir.appendingPathComponent("manifest.json"))
        let sheetURL = existingOverride("sprites/mini.png")
            ?? spritesDir.appendingPathComponent("mini.png")
        let sheet = NSImage(contentsOf: sheetURL).map { SKTexture(image: $0) }
        let soundsRoot = existingOverride("sounds") ?? soundsDir

        window = PetWindow(size: windowSize)
        scene = PetScene(size: windowSize, sheet: sheet, manifest: manifest)
        let view = SKView(frame: NSRect(origin: .zero, size: windowSize))
        view.allowsTransparency = true
        view.presentScene(scene)
        window.contentView = view

        guard let screen = NSScreen.main else { return }
        let floorY = ScreenGeometry.floorY(visibleFrameMinY: screen.visibleFrame.minY)
        roamY = floorY + windowSize.height / 2
        window.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX, y: floorY))
        window.orderFront(nil)

        let lib = AudioLibrary.scan(root: soundsRoot)
        audio = AudioPlayer(library: lib, rng: SeededGenerator(seed: UInt64(Date().timeIntervalSince1970)))

        brain = BehaviorBrain(rng: SeededGenerator(seed: UInt64.random(in: 0...UInt64.max)))
        updateRoamBounds(for: screen)
        bubble     = BubbleOverlay()
        controller = AIController(brain: brain)
        controller.onCommands = { [weak self] commands in
            MainActor.assumeIsolated { self?.apply(commands) }
        }
        controller.onBubble = { [weak self] text in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.bubble.show(text: text, near: self.window)
            }
        }
        input = InputController(window: window)
        input.onEvent = { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                // The drop point becomes the new walking line before the brain
                // reacts, so the cat settles exactly where it was released.
                if case .dragEnded = event { self.anchorRoamLineToWindow() }
                self.controller.handle(event)
            }
        }
        scene.onArrived = { [weak self] in
            MainActor.assumeIsolated { self?.controller.handle(.arrived) }
        }

        controller.start()
        input.start()
        startDisplayLoop()
        setupMenu()
        observeSystem()
    }

    private func apply(_ commands: [Command]) {
        for c in commands {
            switch c {
            case .playState(let s):
                scene.play(state: s)
            case .moveTo(let p):
                // Every destination is pinned to the roam line: the cat only
                // ever travels along the X axis of where it was last dropped.
                scene.walk(toward: CGPoint(x: p.x, y: roamY),
                           windowMid: CGPoint(x: window.frame.midX,
                                              y: window.frame.midY))
            case .lookAt(let p):
                scene.look(towardScreenX: p.x, windowMidX: window.frame.midX)
            case .playSound(let cat):
                audio.play(cat)
            }
        }
    }

    private func startDisplayLoop() {
        displayTimer = Timer.scheduledTimer(withTimeInterval: 1.0/60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepFrame() }
        }
    }

    private func stepFrame() {
        guard let screen = NSScreen.main else { return }
        let v = scene.walkStep(windowMid: CGPoint(x: window.frame.midX,
                                                  y: window.frame.midY))
        if v != .zero {
            // Accumulate in float so sub-pixel eased velocity isn't lost to the
            // window's integer-pixel origin snapping (kills slow-speed stutter).
            precise.x = ScreenGeometry.clampX(precise.x + v.dx, spriteWidth: windowSize.width,
                                              screenMinX: screen.visibleFrame.minX,
                                              screenMaxX: screen.visibleFrame.maxX)
            precise.y = ScreenGeometry.clampY(precise.y + v.dy, spriteHeight: windowSize.height,
                                              screenMinY: screen.visibleFrame.minY,
                                              screenMaxY: screen.visibleFrame.maxY)
            window.setFrameOrigin(NSPoint(x: precise.x.rounded(), y: precise.y.rounded()))
        } else {
            precise = window.frame.origin      // resync when idle/dragged/fallen moved it
        }
    }

    private func setupMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🐱"
        let menu = NSMenu()
        let sleep = menu.addItem(withTitle: "Sleep", action: #selector(menuSleep), keyEquivalent: "")
        let come = menu.addItem(withTitle: "Come here", action: #selector(menuCome), keyEquivalent: "")
        let laser = NSMenuItem(title: "Laser mode", action: #selector(menuLaser), keyEquivalent: "")
        menu.addItem(laser)
        menu.addItem(.separator())
        // Quit keeps a nil target so the action resolves to NSApp via the responder
        // chain; pointing it at self would fail validation and disable the item.
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        [sleep, come, laser].forEach { $0.target = self }
        statusItem.menu = menu
        laserItem = laser
    }

    @objc private func menuSleep() { controller.handle(.menu(.sleep)) }
    @objc private func menuCome()  { controller.handle(.menu(.comeHere)) }
    @objc private func menuLaser() {
        laserOn.toggle()
        laserItem?.state = laserOn ? .on : .off
        controller.handle(.laserMode(laserOn))
    }

    private func observeSystem() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.controller.pause(); self?.displayTimer?.invalidate(); self?.displayTimer = nil
            }
        }
        nc.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.controller.resume(); self?.startDisplayLoop()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recomputeFloor() }
        }
    }

    private func recomputeFloor() {
        guard let screen = NSScreen.main else { return }
        var o = window.frame.origin
        o.x = ScreenGeometry.clampX(o.x, spriteWidth: windowSize.width,
                                    screenMinX: screen.visibleFrame.minX,
                                    screenMaxX: screen.visibleFrame.maxX)
        o.y = ScreenGeometry.clampY(o.y, spriteHeight: windowSize.height,
                                    screenMinY: screen.visibleFrame.minY,
                                    screenMaxY: screen.visibleFrame.maxY)
        window.setFrameOrigin(o)
        // Re-anchor the roam line to wherever the cat ended up after clamping,
        // so a vanished monitor can't leave the line off screen.
        anchorRoamLineToWindow()
    }

    /// The cat roams a horizontal line only: zero-height rect whose Y is the
    /// window-center of the last drop point. Wander targets are window centers,
    /// so X is inset by half the window to keep the cat fully on screen.
    private func updateRoamBounds(for screen: NSScreen) {
        let minX = screen.visibleFrame.minX + windowSize.width / 2
        let maxX = screen.visibleFrame.maxX - windowSize.width / 2
        brain.roamBounds = CGRect(x: minX, y: roamY,
                                  width: max(0, maxX - minX),
                                  height: 0)
    }

    /// Make the window's current center Y the walking line (clamped on screen).
    private func anchorRoamLineToWindow() {
        guard let screen = NSScreen.main else { return }
        let clampedOriginY = ScreenGeometry.clampY(window.frame.origin.y,
                                                   spriteHeight: windowSize.height,
                                                   screenMinY: screen.visibleFrame.minY,
                                                   screenMaxY: screen.visibleFrame.maxY)
        roamY = clampedOriginY + windowSize.height / 2
        updateRoamBounds(for: screen)
    }

    private func userOverride(_ rel: String) -> URL? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return base?.appendingPathComponent("Coompanion/\(rel)")
    }

    /// userOverride path, but only if it actually exists on disk.
    private func existingOverride(_ rel: String) -> URL? {
        guard let url = userOverride(rel),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
}
