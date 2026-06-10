import SpriteKit
import CoompanionCore

/// Renders the cat from a sprite sheet, walks it toward a target x,
/// and reports facing.
final class PetScene: SKScene {
    private let sprite = SKSpriteNode()
    private var sheet: SKTexture?
    private var manifest: AnimationManifest?
    private var currentState: PetState = .idle
    private var target: CGPoint?            // screen point to walk toward (window center)
    private var facingLeft = false
    private var velocity = CGVector.zero    // eased px/frame, smoothed toward desired

    private let walkEasing: CGFloat = 0.18   // velocity smoothing (accel-in / decel-out)

    /// px/frame at full stride — chasing a laser is a sprint, walking is a stroll.
    private var maxMoveSpeed: CGFloat { currentState == .chase ? 5.0 : 0.9 }
    /// Velocity that maps to anim speed 1.0, so leg-cycle rate tracks ground speed
    /// for both gaits (chase's run loop covers more ground per stride).
    private var strideVelocity: CGFloat { currentState == .chase ? 4.0 : 0.9 }

    /// Called once when a walk target is reached.
    var onArrived: (() -> Void)?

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
        if state == currentState, manifest?.states[state.rawValue]?.loop == true,
           sprite.action(forKey: "anim") != nil {
            return   // already looping this state; restarting would snap to frame 0
        }
        currentState = state
        if state != .walk && state != .chase {
            // Leaving locomotion must drop the walk target, or the window keeps
            // gliding across the screen in a sitting/sleeping pose.
            target = nil; velocity = .zero; sprite.speed = 1
        }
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

    /// Walk toward a screen-space point. The window's current center is passed in.
    func walk(toward point: CGPoint, windowMid: CGPoint) {
        target = point
        facingLeft = point.x < windowMid.x
        sprite.xScale = facingLeft ? -1 : 1
        if currentState != .walk && currentState != .chase { play(state: .walk) }
    }

    func look(towardScreenX x: CGFloat, windowMidX: CGFloat) {
        facingLeft = x < windowMidX
        sprite.xScale = facingLeft ? -1 : 1
    }

    /// Returns the eased per-frame delta toward the walk target given the window's
    /// center, and clears the target when close. AppCoordinator calls this each frame.
    /// Velocity accelerates in and decelerates out; leg-cycle speed tracks it so the
    /// feet don't slide.
    func walkStep(windowMid: CGPoint) -> CGVector {
        guard let t = target else {
            if velocity != .zero { velocity = .zero; sprite.speed = 1 }
            return .zero
        }
        let remaining = CGVector(dx: t.x - windowMid.x, dy: t.y - windowMid.y)
        let distance = hypot(remaining.dx, remaining.dy)
        let speed = hypot(velocity.dx, velocity.dy)
        if distance < 3 && speed < 0.4 {
            target = nil; velocity = .zero; sprite.speed = 1
            onArrived?()
            return .zero
        }
        // Desired velocity points at the target, scales with distance
        // (natural decel near target), clamped to the gait's top speed.
        var desired = CGVector(dx: remaining.dx * 0.15, dy: remaining.dy * 0.15)
        let desiredMag = hypot(desired.dx, desired.dy)
        if desiredMag > maxMoveSpeed {
            desired.dx *= maxMoveSpeed / desiredMag
            desired.dy *= maxMoveSpeed / desiredMag
        }
        // Smooth toward desired → accel-in at start, decel-out at end.
        velocity.dx += (desired.dx - velocity.dx) * walkEasing
        velocity.dy += (desired.dy - velocity.dy) * walkEasing
        // Face the direction of travel, with a dead zone so it doesn't flip-flop.
        if abs(velocity.dx) > 0.3 {
            facingLeft = velocity.dx < 0
            sprite.xScale = facingLeft ? -1 : 1
        }
        // Sync leg-cycle rate to ground speed so the stride matches travel (no foot-slide).
        sprite.speed = max(0.5, min(1.4, hypot(velocity.dx, velocity.dy) / strideVelocity))
        return velocity
    }
}
