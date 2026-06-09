import AppKit
import SpriteKit
import CoompanionCore

/// Assembles the window, scene, brain, input and audio into a running app,
/// and drives walking + gravity from a 60fps display timer.
@MainActor
final class AppCoordinator: NSObject, NSApplicationDelegate {
    private let windowSize = NSSize(width: 128, height: 128)
    private var window: PetWindow!
    private var scene: PetScene!
    private var input: InputController!
    private var controller: LocalController!
    private var audio: AudioPlayer!
    private var statusItem: NSStatusItem!
    private var fallingVelocity: CGFloat = 0
    private var preciseX: CGFloat = 0       // subpixel x accumulator (window snaps to int px)
    private var floorY: CGFloat = 0
    private var displayTimer: Timer?
    private var isFalling = false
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
        floorY = ScreenGeometry.floorY(visibleFrameMinY: screen.visibleFrame.minY)
        window.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX, y: floorY))
        window.orderFront(nil)

        let lib = AudioLibrary.scan(root: soundsRoot)
        audio = AudioPlayer(library: lib, rng: SeededGenerator(seed: UInt64(Date().timeIntervalSince1970)))

        let brain = BehaviorBrain(rng: SeededGenerator(seed: UInt64.random(in: 0...UInt64.max)))
        controller = LocalController(brain: brain)
        controller.onCommands = { [weak self] commands in
            MainActor.assumeIsolated { self?.apply(commands) }
        }
        input = InputController(window: window)
        input.onEvent = { [weak self] event in
            MainActor.assumeIsolated { self?.controller.handle(event) }
        }
        scene.onLanded = { [weak self] in
            MainActor.assumeIsolated { self?.controller.handle(.landed) }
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
                if s == .falling { isFalling = true; fallingVelocity = 0 }
                scene.play(state: s)
            case .moveTo(let x):
                scene.walk(towardScreenX: x, windowMidX: window.frame.midX)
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
        if isFalling {
            fallingVelocity += 0.8
            var o = window.frame.origin
            o.y -= fallingVelocity
            if o.y <= floorY {
                o.y = floorY; isFalling = false; window.setFrameOrigin(o)
                controller.handle(.landed)
            } else { window.setFrameOrigin(o) }
            return
        }
        let dx = scene.walkStep(windowMidX: window.frame.midX)
        if dx != 0 {
            // Accumulate in float so sub-pixel eased velocity isn't lost to the
            // window's integer-pixel origin snapping (kills slow-speed stutter).
            preciseX = ScreenGeometry.clampX(preciseX + dx, spriteWidth: windowSize.width,
                                             screenMinX: screen.visibleFrame.minX,
                                             screenMaxX: screen.visibleFrame.maxX)
            var o = window.frame.origin
            o.x = preciseX.rounded()
            window.setFrameOrigin(o)
        } else {
            preciseX = window.frame.origin.x   // resync when idle/dragged/fallen moved it
        }
    }

    private func setupMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🐱"
        let menu = NSMenu()
        menu.addItem(withTitle: "Sleep", action: #selector(menuSleep), keyEquivalent: "")
        menu.addItem(withTitle: "Come here", action: #selector(menuCome), keyEquivalent: "")
        let laser = NSMenuItem(title: "Laser mode", action: #selector(menuLaser), keyEquivalent: "")
        menu.addItem(laser)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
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
        floorY = ScreenGeometry.floorY(visibleFrameMinY: screen.visibleFrame.minY)
        var o = window.frame.origin
        if ScreenGeometry.isOffscreen(originX: o.x, spriteWidth: windowSize.width,
                                      screenMinX: screen.visibleFrame.minX,
                                      screenMaxX: screen.visibleFrame.maxX) {
            o.x = ScreenGeometry.clampX(o.x, spriteWidth: windowSize.width,
                                        screenMinX: screen.visibleFrame.minX,
                                        screenMaxX: screen.visibleFrame.maxX)
        }
        o.y = floorY
        window.setFrameOrigin(o)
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
