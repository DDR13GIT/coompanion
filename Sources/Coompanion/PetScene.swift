import SpriteKit
import CoompanionCore

/// Renders the cat from a sprite sheet, walks it toward a target x,
/// and reports facing. Falling/gravity is driven by AppCoordinator.
final class PetScene: SKScene {
    private let sprite = SKSpriteNode()
    private var sheet: SKTexture?
    private var manifest: AnimationManifest?
    private var currentState: PetState = .idle
    private var targetX: CGFloat?           // window-screen x to walk toward
    private var facingLeft = false
    private var walkVelocity: CGFloat = 0   // eased px/frame, smoothed toward desired

    private let maxWalkSpeed: CGFloat = 4.5  // px/frame at full stride
    private let walkEasing: CGFloat = 0.18   // velocity smoothing (accel-in / decel-out)

    /// Called when a falling cat reaches the floor.
    var onLanded: (() -> Void)?
    /// Called each frame with the desired window origin delta in x (screen space).
    var onWalkStep: ((CGFloat) -> Void)?

    init(size: CGSize, sheet: SKTexture?, manifest: AnimationManifest?) {
        self.sheet = sheet
        self.manifest = manifest
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = .clear
        sprite.size = size
        sprite.position = CGPoint(x: size.width/2, y: size.height/2)
        addChild(sprite)
        play(state: .idle)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func texture(_ index: Int) -> SKTexture? {
        guard let sheet, let m = manifest else { return nil }
        let fs = CGSize(width: m.frameSize[0], height: m.frameSize[1])
        let rect = SpriteSheetSlicer.frameRect(index: index, frameSize: fs,
                                               sheetSize: sheet.size())
        let t = SKTexture(rect: rect, in: sheet)
        t.filteringMode = .linear   // smooth vector art downscaled — linear, not pixel-art nearest
        return t
    }

    func play(state: PetState) {
        currentState = state
        sprite.removeAction(forKey: "anim")
        guard let anim = manifest?.states[state.rawValue],
              !anim.frames.isEmpty else {
            sprite.color = .magenta; sprite.colorBlendFactor = 1   // missing-asset fallback
            return
        }
        sprite.colorBlendFactor = 0
        let textures = anim.frames.compactMap { texture($0) }
        guard !textures.isEmpty else {
            sprite.color = .magenta; sprite.colorBlendFactor = 1; return
        }
        let step = SKAction.animate(with: textures,
                                    timePerFrame: 1.0 / anim.fps,
                                    resize: false, restore: false)
        sprite.run(anim.loop ? .repeatForever(step) : step, withKey: "anim")
    }

    /// Walk toward a screen-space x. The window's current midX is passed in.
    func walk(towardScreenX x: CGFloat, windowMidX: CGFloat) {
        targetX = x
        facingLeft = x < windowMidX
        sprite.xScale = facingLeft ? -1 : 1
        if currentState != .walk && currentState != .chase { play(state: .walk) }
    }

    func look(towardScreenX x: CGFloat, windowMidX: CGFloat) {
        facingLeft = x < windowMidX
        sprite.xScale = facingLeft ? -1 : 1
    }

    func beginFalling() { play(state: .falling) }

    /// Returns the eased per-frame x delta toward the walk target given the window's
    /// midX, and clears the target when close. AppCoordinator calls this each frame.
    /// Velocity accelerates in and decelerates out; leg-cycle speed tracks it so the
    /// feet don't slide.
    func walkStep(windowMidX: CGFloat) -> CGFloat {
        guard let tx = targetX else {
            if walkVelocity != 0 { walkVelocity = 0; sprite.speed = 1 }
            return 0
        }
        let remaining = tx - windowMidX
        if abs(remaining) < 2 && abs(walkVelocity) < 0.4 {
            targetX = nil; walkVelocity = 0; sprite.speed = 1
            return 0
        }
        // Desired speed scales with distance (natural decel near target), clamped.
        let desired = max(-maxWalkSpeed, min(maxWalkSpeed, remaining * 0.15))
        // Smooth toward desired → accel-in at start, decel-out at end.
        walkVelocity += (desired - walkVelocity) * walkEasing
        // Sync leg-cycle rate to ground speed so the stride matches travel (no foot-slide).
        sprite.speed = max(0.35, min(1.6, abs(walkVelocity) / 3.0))
        return walkVelocity
    }
}
