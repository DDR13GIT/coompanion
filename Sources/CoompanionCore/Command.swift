import CoreGraphics

/// Abstract instructions the brain emits. The body (scene/window/audio)
/// interprets them. The AI driver will emit these same commands later.
public enum Command: Equatable, Sendable {
    case playState(PetState)
    case moveTo(x: CGFloat)
    case lookAt(CGPoint)
    case playSound(SoundCategory)
}

/// Things the world tells the brain about.
public enum InputEvent: Equatable, Sendable {
    case click
    case dragBegan
    case dragEnded
    case landed            // scene reports the cat hit the floor
    case cursorMoved(CGPoint)
    case laserMode(Bool)
    case menu(MenuCommand)
}

public enum MenuCommand: Equatable, Sendable {
    case sleep
    case comeHere
}

public enum SoundCategory: String, CaseIterable, Sendable {
    case meow, purr, chirp, startle
}
