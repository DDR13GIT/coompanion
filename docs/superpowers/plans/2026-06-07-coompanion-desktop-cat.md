# Coompanion Desktop Cat Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship a macOS desktop pet — a sprite of the cat Mini that roams the bottom of the screen, animates with character, meows on a timer, follows the cursor, and can be dragged/played with — built so an AI driver drops in later at one seam.

**Architecture:** SwiftPM package with a pure-logic library (`CoompanionCore`: state machine, asset/audio selection, geometry — all unit-tested) and an AppKit/SpriteKit executable (`Coompanion`: a transparent always-on-top window that *is* the cat). The brain emits abstract `Command`s; a `LocalController` drives it now, an `AIController` later — same seam.

**Tech Stack:** Swift 6.3, AppKit, SpriteKit, AVFoundation, SwiftPM (no full Xcode — command-line tools only; the executable is wrapped into a `.app` bundle by a build script).

---

## Testing Convention (READ FIRST — supersedes test snippets below)

This machine has **no full Xcode** (so `import XCTest` fails) and swift-testing's
runner **exits 0 without executing** under command-line tools on macOS 26 (a
false-green hazard). So tests are a **plain executable target** `CoompanionTests`,
run with `swift run CoompanionTests` — real asserts, non-zero exit on failure.

`TestHarness.swift` already exists and provides:
```swift
final class TestRunner {
    func test(_ name: String, _ body: () -> Void)
    func expect(_ condition: Bool, _ message: @autoclosure () -> String = "", file:..., line:...)
    func expectEqual<T: Equatable>(_ a: T, _ b: T, file:..., line:...)
    func expectThrows(_ body: () throws -> Void, file:..., line:...)
    func finish() -> Never   // prints "N passed, M failed"; exit(M==0 ? 0 : 1)
}
```

**Translate every `import Testing` snippet in the tasks below to harness style:**
- `@Test func fooBar() { #expect(x == y) }`
  → in `FooTests.swift`: `func runFooTests(_ t: TestRunner) { t.test("fooBar") { t.expectEqual(x, y) } }`
- `#expect(cond)` → `t.expect(cond)`; `#expect(a == b)` → `t.expectEqual(a, b)`
- `#expect(throws:) { ... }` → `t.expectThrows { ... }`
- For RNG params, `var g: any RandomNumberGenerator = SeededGenerator(seed: ...)`.
- After adding a suite, **add `run<Suite>Tests(t)` to `main.swift`** before `t.finish()`.
- Run the suite with `swift run CoompanionTests` (NOT `swift test`). Expected line: `N passed, 0 failed`.

The production code in each task is unchanged — only the test framing differs.

## File Structure

```
Package.swift
Sources/
  CoompanionCore/              # pure logic, no AppKit — fully unit-tested
    PetState.swift             # PetState, SoundCategory enums
    Command.swift              # Command, InputEvent, MenuCommand
    SeededGenerator.swift      # deterministic RNG for tests
    PersonalityConfig.swift    # tunable personality knobs
    TransitionTable.swift      # weighted autonomous transitions
    BehaviorBrain.swift        # the state machine
    AnimationManifest.swift    # sprite-sheet manifest model + loader
    SpriteSheetSlicer.swift    # frame-rect math (pure)
    AudioLibrary.swift         # sound-folder scan + clip selection
    ScreenGeometry.swift       # floor/bounds/clamp math (pure)
  Coompanion/                  # AppKit/SpriteKit body — manual smoke-tested
    main.swift                 # entry point
    AppCoordinator.swift       # lifecycle, menubar, wiring, command sink
    PetWindow.swift            # transparent always-on-top window
    PetScene.swift             # SpriteKit render + motion + gravity
    InputController.swift      # cursor/click/drag → InputEvent
    LocalController.swift      # tick timer + event forwarding
    AudioPlayer.swift          # AVFoundation playback
    Resources/
      sprites/mini.png         # placeholder sprite sheet (generated)
      sprites/manifest.json    # generated alongside
      sounds/meow/ purr/ chirp/ startle/   # (empty dirs ok in v1)
Tests/
  CoompanionTests/               # executable test target (see Testing Convention)
    TestHarness.swift            # TestRunner: expect/expectEqual/expectThrows/finish
    main.swift                   # calls each run<Suite>Tests(t), then t.finish()
    SmokeTests.swift
    BehaviorBrainTests.swift
    TransitionTableTests.swift
    AnimationManifestTests.swift
    SpriteSheetSlicerTests.swift
    AudioLibraryTests.swift
    ScreenGeometryTests.swift
Tools/
  GeneratePlaceholderSheet.swift   # CoreGraphics → placeholder mini.png + manifest
scripts/
  build-app.sh                 # wrap executable into Coompanion.app
```

**Design rule:** anything testable without a screen lives in `CoompanionCore`. The executable holds only thin, hard-to-unit-test glue (windows, scene, AV, monitors) and is verified by a manual smoke checklist.

---

## Task 1: SwiftPM scaffold + first passing test

**Files:**
- Create: `Package.swift`
- Create: `Sources/CoompanionCore/PetState.swift`
- Create: `Sources/Coompanion/main.swift`
- Test: `Tests/CoompanionCoreTests/SmokeTests.swift`

- [ ] **Step 1: Write `Package.swift`**

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Coompanion",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CoompanionCore"),
        .executableTarget(
            name: "Coompanion",
            dependencies: ["CoompanionCore"],
            resources: [.copy("Resources")]
        ),
        .testTarget(
            name: "CoompanionCoreTests",
            dependencies: ["CoompanionCore"]
        ),
    ]
)
```

- [ ] **Step 2: Create a minimal `PetState.swift` so the library compiles**

```swift
public enum PetState: String, CaseIterable, Sendable {
    case idle, walk, sit, sleep, groom, meow, lookAtCursor, chase, startled, dragged, falling
}
```

- [ ] **Step 3: Create a minimal `main.swift` so the executable compiles**

```swift
import CoompanionCore

// Real app wiring arrives in Task 14. For now prove the toolchain links.
print("Coompanion: \(PetState.allCases.count) states")
```

- [ ] **Step 4: Create `Sources/Coompanion/Resources/.gitkeep`**

Run: `mkdir -p Sources/Coompanion/Resources/sprites Sources/Coompanion/Resources/sounds && touch Sources/Coompanion/Resources/.gitkeep`

(SwiftPM `.copy("Resources")` requires the directory to exist at build time.)

- [ ] **Step 5: Write the smoke test**

```swift
import Testing
@testable import CoompanionCore

@Test func allStatesPresent() {
    #expect(PetState.allCases.count == 11)
    #expect(PetState(rawValue: "idle") == .idle)
}
```

- [ ] **Step 6: Run the test, expect PASS**

Run: `swift test`
Expected: build succeeds, `allStatesPresent` passes.

- [ ] **Step 7: Commit**

```bash
git add Package.swift Sources Tests
git commit -m "feat: SwiftPM scaffold with CoompanionCore + executable"
```

---

## Task 2: Command & InputEvent vocabulary

**Files:**
- Create: `Sources/CoompanionCore/Command.swift`

- [ ] **Step 1: Write the failing test**

`Tests/CoompanionCoreTests/CommandTests.swift`:
```swift
import Testing
import CoreGraphics
@testable import CoompanionCore

@Test func commandsAreEquatable() {
    #expect(Command.playState(.walk) == Command.playState(.walk))
    #expect(Command.playState(.walk) != Command.playState(.sit))
    #expect(Command.moveTo(x: 10) == Command.moveTo(x: 10))
}

@Test func inputEventsAreEquatable() {
    #expect(InputEvent.click == InputEvent.click)
    #expect(InputEvent.laserMode(true) != InputEvent.laserMode(false))
}
```

- [ ] **Step 2: Run, expect FAIL** — `cannot find 'Command' in scope`.

Run: `swift test --filter CommandTests`

- [ ] **Step 3: Implement `Command.swift`**

```swift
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
```

- [ ] **Step 4: Run, expect PASS**

Run: `swift test --filter CommandTests`

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/Command.swift Tests/CoompanionCoreTests/CommandTests.swift
git commit -m "feat: Command/InputEvent vocabulary"
```

---

## Task 3: Deterministic seeded RNG

**Files:**
- Create: `Sources/CoompanionCore/SeededGenerator.swift`

- [ ] **Step 1: Write the failing test**

`Tests/CoompanionCoreTests/SeededGeneratorTests.swift`:
```swift
import Testing
@testable import CoompanionCore

@Test func sameSeedSameSequence() {
    var a = SeededGenerator(seed: 42)
    var b = SeededGenerator(seed: 42)
    let seqA = (0..<5).map { _ in a.next() }
    let seqB = (0..<5).map { _ in b.next() }
    #expect(seqA == seqB)
}

@Test func differentSeedDifferentSequence() {
    var a = SeededGenerator(seed: 1)
    var b = SeededGenerator(seed: 2)
    #expect(a.next() != b.next())
}
```

- [ ] **Step 2: Run, expect FAIL** — `cannot find 'SeededGenerator'`.

- [ ] **Step 3: Implement `SeededGenerator.swift`** (SplitMix64)

```swift
/// Deterministic RNG so brain transitions are reproducible in tests.
public struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    public init(seed: UInt64) { self.state = seed }
    public mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
```

- [ ] **Step 4: Run, expect PASS** — `swift test --filter SeededGeneratorTests`

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/SeededGenerator.swift Tests/CoompanionCoreTests/SeededGeneratorTests.swift
git commit -m "feat: deterministic SeededGenerator"
```

---

## Task 4: PersonalityConfig

**Files:**
- Create: `Sources/CoompanionCore/PersonalityConfig.swift`

- [ ] **Step 1: Write the failing test**

`Tests/CoompanionCoreTests/PersonalityConfigTests.swift`:
```swift
import Testing
@testable import CoompanionCore

@Test func defaultsAreMidRange() {
    let c = PersonalityConfig.default
    #expect(c.energy == 0.5)
    #expect(c.talkativeness == 0.5)
    #expect(c.idleTimeout == 8)
}
```

- [ ] **Step 2: Run, expect FAIL.**

- [ ] **Step 3: Implement `PersonalityConfig.swift`**

```swift
/// Tunable knobs that bias autonomous behavior. These ARE the personality.
public struct PersonalityConfig: Equatable, Sendable {
    public var energy: Double         // 0..1: biases walk/chase up, sleep down
    public var clinginess: Double     // 0..1: reaction strength to cursor
    public var talkativeness: Double  // 0..1: meow frequency
    public var idleTimeout: Double    // seconds before boredom

    public init(energy: Double = 0.5, clinginess: Double = 0.5,
                talkativeness: Double = 0.5, idleTimeout: Double = 8) {
        self.energy = energy
        self.clinginess = clinginess
        self.talkativeness = talkativeness
        self.idleTimeout = idleTimeout
    }

    public static let `default` = PersonalityConfig()
}
```

- [ ] **Step 4: Run, expect PASS.**

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/PersonalityConfig.swift Tests/CoompanionCoreTests/PersonalityConfigTests.swift
git commit -m "feat: PersonalityConfig knobs"
```

---

## Task 5: Weighted transition table

**Files:**
- Create: `Sources/CoompanionCore/TransitionTable.swift`

- [ ] **Step 1: Write the failing test**

`Tests/CoompanionCoreTests/TransitionTableTests.swift`:
```swift
import Testing
@testable import CoompanionCore

@Test func idleHasMultipleCandidates() {
    let cands = TransitionTable.candidates(from: .idle, config: .default)
    #expect(cands.count > 1)
    #expect(cands.allSatisfy { $0.weight >= 0 })
}

@Test func pickIsDeterministicForSeed() {
    let cands = TransitionTable.candidates(from: .idle, config: .default)
    var g1: any RandomNumberGenerator = SeededGenerator(seed: 7)
    var g2: any RandomNumberGenerator = SeededGenerator(seed: 7)
    let a = TransitionTable.pick(from: cands, using: &g1)
    let b = TransitionTable.pick(from: cands, using: &g2)
    #expect(a == b)
}

@Test func highEnergyFavorsWalkOverSleep() {
    let energetic = PersonalityConfig(energy: 1.0)
    let cands = TransitionTable.candidates(from: .idle, config: energetic)
    let walk = cands.first { $0.state == .walk }!.weight
    let sleep = cands.first { $0.state == .sleep }!.weight
    #expect(walk > sleep)
}
```

- [ ] **Step 2: Run, expect FAIL.**

- [ ] **Step 3: Implement `TransitionTable.swift`**

```swift
public struct WeightedState: Equatable, Sendable {
    public let state: PetState
    public let weight: Double
    public init(state: PetState, weight: Double) {
        self.state = state; self.weight = weight
    }
}

public enum TransitionTable {
    /// Allowed next-states + weights for autonomous transitions.
    /// Event-driven states (chase/dragged/falling/startled) stay put under tick.
    public static func candidates(from state: PetState,
                                  config: PersonalityConfig) -> [WeightedState] {
        switch state {
        case .idle:
            return [
                .init(state: .sit,   weight: 0.30),
                .init(state: .walk,  weight: 0.25 + config.energy * 0.25),
                .init(state: .groom, weight: 0.15),
                .init(state: .sleep, weight: 0.10 * (1 - config.energy)),
                .init(state: .meow,  weight: 0.10 * config.talkativeness),
                .init(state: .idle,  weight: 0.10),
            ]
        case .walk:
            return [
                .init(state: .idle, weight: 0.40),
                .init(state: .walk, weight: 0.30),
                .init(state: .sit,  weight: 0.30),
            ]
        case .sit:
            return [
                .init(state: .idle,  weight: 0.40),
                .init(state: .groom, weight: 0.20),
                .init(state: .sleep, weight: 0.20 * (1 - config.energy)),
                .init(state: .sit,   weight: 0.20),
            ]
        case .sleep:
            return [
                .init(state: .sleep, weight: 0.80),
                .init(state: .groom, weight: 0.20),
            ]
        case .groom:
            return [
                .init(state: .idle, weight: 0.60),
                .init(state: .sit,  weight: 0.40),
            ]
        case .meow, .lookAtCursor, .startled:
            return [.init(state: .idle, weight: 1.0)]
        case .chase, .dragged, .falling:
            return [.init(state: state, weight: 1.0)]
        }
    }

    /// Weighted random choice. Deterministic for a given generator state.
    public static func pick(from candidates: [WeightedState],
                            using rng: inout any RandomNumberGenerator) -> PetState {
        let total = candidates.reduce(0.0) { $0 + max(0, $1.weight) }
        guard total > 0 else { return candidates.first?.state ?? .idle }
        var roll = Double.random(in: 0..<total, using: &rng)
        for c in candidates {
            roll -= max(0, c.weight)
            if roll < 0 { return c.state }
        }
        return candidates.last!.state
    }
}
```

- [ ] **Step 4: Run, expect PASS.**

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/TransitionTable.swift Tests/CoompanionCoreTests/TransitionTableTests.swift
git commit -m "feat: weighted transition table"
```

---

## Task 6: BehaviorBrain — autonomous tick

**Files:**
- Create: `Sources/CoompanionCore/BehaviorBrain.swift`

- [ ] **Step 1: Write the failing test**

`Tests/CoompanionCoreTests/BehaviorBrainTests.swift`:
```swift
import Testing
import CoreGraphics
@testable import CoompanionCore

private func brain(seed: UInt64, state: PetState = .idle) -> BehaviorBrain {
    BehaviorBrain(state: state, config: .default,
                  rng: SeededGenerator(seed: seed))
}

@Test func tickEmitsPlayStateForNewState() {
    let b = brain(seed: 1)
    let cmds = b.tick()
    #expect(cmds.contains { if case .playState = $0 { return true } else { return false } })
}

@Test func tickIsDeterministic() {
    let b1 = brain(seed: 99)
    let b2 = brain(seed: 99)
    #expect(b1.tick() == b2.tick())
}

@Test func tickDoesNotLeaveDraggedState() {
    let b = brain(seed: 1, state: .dragged)
    _ = b.tick()
    #expect(b.state == .dragged)  // only an event can end a drag
}
```

- [ ] **Step 2: Run, expect FAIL.**

- [ ] **Step 3: Implement the autonomous half of `BehaviorBrain.swift`**

```swift
import CoreGraphics

/// Pure-logic state machine. Decides WHAT the cat does; emits Commands.
/// No AppKit. The only stateful brain in the app.
public final class BehaviorBrain {
    public private(set) var state: PetState
    private let config: PersonalityConfig
    private var rng: any RandomNumberGenerator
    private var laserMode = false
    private var lastCursor: CGPoint = .zero

    public init(state: PetState = .idle,
                config: PersonalityConfig = .default,
                rng: any RandomNumberGenerator) {
        self.state = state
        self.config = config
        self.rng = rng
    }

    /// Autonomous step, called by the controller on a timer.
    public func tick() -> [Command] {
        switch state {
        case .dragged, .falling, .chase:
            return []   // these end only via events
        default:
            break
        }
        let cands = TransitionTable.candidates(from: state, config: config)
        let next = TransitionTable.pick(from: cands, using: &rng)
        return transition(to: next)
    }

    /// Apply a state change and emit the matching commands (incl. sound).
    func transition(to next: PetState) -> [Command] {
        state = next
        var cmds: [Command] = [.playState(next)]
        switch next {
        case .meow:  cmds.append(.playSound(.meow))
        case .sit:   cmds.append(.playSound(.purr))
        default:     break
        }
        return cmds
    }
}
```

- [ ] **Step 4: Run, expect PASS.**

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/BehaviorBrain.swift Tests/CoompanionCoreTests/BehaviorBrainTests.swift
git commit -m "feat: BehaviorBrain autonomous tick"
```

---

## Task 7: BehaviorBrain — event interrupts

**Files:**
- Modify: `Sources/CoompanionCore/BehaviorBrain.swift`

- [ ] **Step 1: Add failing tests**

Append to `BehaviorBrainTests.swift`:
```swift
@Test func clickStartlesAndMeows() {
    let b = brain(seed: 1)
    let cmds = b.handle(.click)
    #expect(b.state == .startled)
    #expect(cmds.contains(.playSound(.startle)))
}

@Test func dragThenDropThenLand() {
    let b = brain(seed: 1)
    _ = b.handle(.dragBegan)
    #expect(b.state == .dragged)
    _ = b.handle(.dragEnded)
    #expect(b.state == .falling)
    _ = b.handle(.landed)
    #expect(b.state == .sit)
}

@Test func laserModeEntersChaseAndChirps() {
    let b = brain(seed: 1)
    let cmds = b.handle(.laserMode(true))
    #expect(b.state == .chase)
    #expect(cmds.contains(.playSound(.chirp)))
}

@Test func cursorMoveInLaserModeMovesTowardCursor() {
    let b = brain(seed: 1)
    _ = b.handle(.laserMode(true))
    let cmds = b.handle(.cursorMoved(CGPoint(x: 300, y: 0)))
    #expect(cmds.contains(.moveTo(x: 300)))
    #expect(cmds.contains(.lookAt(CGPoint(x: 300, y: 0))))
}

@Test func cursorMoveWithoutLaserOnlyLooks() {
    let b = brain(seed: 1)
    let cmds = b.handle(.cursorMoved(CGPoint(x: 120, y: 0)))
    #expect(cmds == [.lookAt(CGPoint(x: 120, y: 0))])
}
```

- [ ] **Step 2: Run, expect FAIL** — `value has no member 'handle'`.

- [ ] **Step 3: Add `handle(_:)` to `BehaviorBrain`**

Insert inside the class, after `tick()`:
```swift
    /// Event-driven transitions. Always override autonomous behavior.
    public func handle(_ event: InputEvent) -> [Command] {
        switch event {
        case .click:
            return transition(to: .startled) + [.playSound(.startle)]
        case .dragBegan:
            return transition(to: .dragged)
        case .dragEnded:
            return transition(to: .falling)
        case .landed:
            return transition(to: .sit)
        case .laserMode(let on):
            laserMode = on
            return on
                ? transition(to: .chase) + [.playSound(.chirp)]
                : transition(to: .idle)
        case .cursorMoved(let p):
            lastCursor = p
            if laserMode { return [.lookAt(p), .moveTo(x: p.x)] }
            return [.lookAt(p)]
        case .menu(.sleep):
            return transition(to: .sleep)
        case .menu(.comeHere):
            return transition(to: .walk) + [.moveTo(x: lastCursor.x)]
        }
    }
```

Note: `transition(to: .sit)` already appends `.playSound(.purr)`; the landed-after-drop test only checks `state == .sit`, so the extra purr is fine.

- [ ] **Step 4: Run, expect PASS** — `swift test --filter BehaviorBrainTests`

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/BehaviorBrain.swift Tests/CoompanionCoreTests/BehaviorBrainTests.swift
git commit -m "feat: BehaviorBrain event interrupts"
```

---

## Task 8: AnimationManifest model + loader with fallback

**Files:**
- Create: `Sources/CoompanionCore/AnimationManifest.swift`

- [ ] **Step 1: Write the failing test**

`Tests/CoompanionCoreTests/AnimationManifestTests.swift`:
```swift
import Testing
import Foundation
@testable import CoompanionCore

private let sampleJSON = """
{
  "frameSize": [64, 64],
  "states": {
    "idle": { "frames": [0,1,2,1], "fps": 4, "loop": true },
    "walk": { "frames": [8,9,10,11], "fps": 8, "loop": true }
  }
}
""".data(using: .utf8)!

@Test func decodesManifest() throws {
    let m = try JSONDecoder().decode(AnimationManifest.self, from: sampleJSON)
    #expect(m.frameSize == [64, 64])
    #expect(m.states["idle"]?.frames == [0,1,2,1])
    #expect(m.states["walk"]?.fps == 8)
}

@Test func loaderPrefersUserFolder() throws {
    let userURL = URL(fileURLWithPath: "/user/manifest.json")
    let bundledURL = URL(fileURLWithPath: "/bundled/manifest.json")
    let m = try AnimationLibrary.loadManifest(
        userURL: userURL, bundledURL: bundledURL,
        fileExists: { $0 == userURL },
        readData: { _ in sampleJSON })
    #expect(m.states["idle"] != nil)
}

@Test func loaderFallsBackToBundled() throws {
    let userURL = URL(fileURLWithPath: "/user/manifest.json")
    let bundledURL = URL(fileURLWithPath: "/bundled/manifest.json")
    var readURLs: [URL] = []
    _ = try AnimationLibrary.loadManifest(
        userURL: userURL, bundledURL: bundledURL,
        fileExists: { $0 == bundledURL },          // user missing
        readData: { readURLs.append($0); return sampleJSON })
    #expect(readURLs == [bundledURL])
}

@Test func loaderThrowsWhenNonePresent() {
    let bundledURL = URL(fileURLWithPath: "/bundled/manifest.json")
    #expect(throws: AnimationLibraryError.notFound) {
        _ = try AnimationLibrary.loadManifest(
            userURL: nil, bundledURL: bundledURL,
            fileExists: { _ in false },
            readData: { _ in Data() })
    }
}
```

- [ ] **Step 2: Run, expect FAIL.**

- [ ] **Step 3: Implement `AnimationManifest.swift`**

```swift
import Foundation

public struct AnimationManifest: Codable, Equatable, Sendable {
    public struct StateAnim: Codable, Equatable, Sendable {
        public let frames: [Int]
        public let fps: Double
        public let loop: Bool
    }
    public let frameSize: [Int]            // [width, height]
    public let states: [String: StateAnim]
}

public enum AnimationLibraryError: Error, Equatable {
    case notFound
}

public struct AnimationLibrary {
    public let manifest: AnimationManifest
    public init(manifest: AnimationManifest) { self.manifest = manifest }

    /// Try the user override folder first, then the bundled default.
    public static func loadManifest(
        userURL: URL?,
        bundledURL: URL,
        fileExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) },
        readData: (URL) throws -> Data = { try Data(contentsOf: $0) }
    ) throws -> AnimationManifest {
        for url in [userURL, bundledURL].compactMap({ $0 }) where fileExists(url) {
            if let data = try? readData(url),
               let m = try? JSONDecoder().decode(AnimationManifest.self, from: data) {
                return m
            }
        }
        throw AnimationLibraryError.notFound
    }

    public func anim(for state: PetState) -> AnimationManifest.StateAnim? {
        manifest.states[state.rawValue]
    }
}
```

- [ ] **Step 4: Run, expect PASS.**

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/AnimationManifest.swift Tests/CoompanionCoreTests/AnimationManifestTests.swift
git commit -m "feat: AnimationManifest model + loader with fallback"
```

---

## Task 9: SpriteSheetSlicer (frame-rect math)

**Files:**
- Create: `Sources/CoompanionCore/SpriteSheetSlicer.swift`

- [ ] **Step 1: Write the failing test**

`Tests/CoompanionCoreTests/SpriteSheetSlicerTests.swift`:
```swift
import Testing
import CoreGraphics
@testable import CoompanionCore

// 256x256 sheet, 64x64 frames → 4 cols, 4 rows.
private let sheet = CGSize(width: 256, height: 256)
private let frame = CGSize(width: 64, height: 64)

@Test func frameZeroIsTopLeftInTextureCoords() {
    // SpriteKit texture origin is bottom-left; row 0 (top) maps to y = 0.75.
    let r = SpriteSheetSlicer.frameRect(index: 0, frameSize: frame, sheetSize: sheet)
    #expect(r.origin.x == 0)
    #expect(r.origin.y == 0.75)
    #expect(r.width == 0.25)
    #expect(r.height == 0.25)
}

@Test func frameFiveIsSecondRowSecondColumn() {
    // index 5 → col 1, row 1 → x=0.25, y(from bottom)= rows-1-row = 2 → 0.5
    let r = SpriteSheetSlicer.frameRect(index: 5, frameSize: frame, sheetSize: sheet)
    #expect(r.origin.x == 0.25)
    #expect(r.origin.y == 0.5)
}
```

- [ ] **Step 2: Run, expect FAIL.**

- [ ] **Step 3: Implement `SpriteSheetSlicer.swift`**

```swift
import CoreGraphics

/// Pure math that maps a frame index in a top-left-origin grid sheet to a
/// normalized rect in SpriteKit's bottom-left-origin texture space.
public enum SpriteSheetSlicer {
    public static func frameRect(index: Int,
                                 frameSize: CGSize,
                                 sheetSize: CGSize) -> CGRect {
        let cols = max(1, Int(sheetSize.width / frameSize.width))
        let rows = max(1, Int(sheetSize.height / frameSize.height))
        let col = index % cols
        let row = (index / cols) % rows
        let nx = frameSize.width / sheetSize.width
        let ny = frameSize.height / sheetSize.height
        let yFromBottom = CGFloat(rows - 1 - row)
        return CGRect(x: CGFloat(col) * nx,
                      y: yFromBottom * ny,
                      width: nx, height: ny)
    }
}
```

- [ ] **Step 4: Run, expect PASS.**

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/SpriteSheetSlicer.swift Tests/CoompanionCoreTests/SpriteSheetSlicerTests.swift
git commit -m "feat: SpriteSheetSlicer frame-rect math"
```

---

## Task 10: AudioLibrary — folder scan + clip selection

**Files:**
- Create: `Sources/CoompanionCore/AudioLibrary.swift`

- [ ] **Step 1: Write the failing test**

`Tests/CoompanionCoreTests/AudioLibraryTests.swift`:
```swift
import Testing
import Foundation
@testable import CoompanionCore

@Test func pickReturnsNilForEmptyCategory() {
    let lib = AudioLibrary(clips: [:])
    var g: any RandomNumberGenerator = SeededGenerator(seed: 1)
    #expect(lib.pick(.meow, using: &g) == nil)
}

@Test func pickReturnsAClipFromCategory() {
    let urls = [URL(fileURLWithPath: "/a/meow1.wav"),
                URL(fileURLWithPath: "/a/meow2.wav")]
    let lib = AudioLibrary(clips: [.meow: urls])
    var g: any RandomNumberGenerator = SeededGenerator(seed: 1)
    let picked = lib.pick(.meow, using: &g)
    #expect(picked != nil)
    #expect(urls.contains(picked!))
}

@Test func scanGroupsAudioFilesByCategoryFolder() {
    let root = URL(fileURLWithPath: "/root")
    let lib = AudioLibrary.scan(root: root) { dir in
        if dir.lastPathComponent == "meow" {
            return [root.appendingPathComponent("meow/m1.wav"),
                    root.appendingPathComponent("meow/notes.txt")]
        }
        return []
    }
    var g: any RandomNumberGenerator = SeededGenerator(seed: 1)
    #expect(lib.pick(.meow, using: &g)?.lastPathComponent == "m1.wav") // .txt filtered out
    #expect(lib.pick(.purr, using: &g) == nil)
}
```

- [ ] **Step 2: Run, expect FAIL.**

- [ ] **Step 3: Implement `AudioLibrary.swift`**

```swift
import Foundation

public struct AudioLibrary {
    private let clips: [SoundCategory: [URL]]
    public init(clips: [SoundCategory: [URL]]) { self.clips = clips }

    public func pick(_ category: SoundCategory,
                     using rng: inout any RandomNumberGenerator) -> URL? {
        guard let list = clips[category], !list.isEmpty else { return nil }
        let idx = Int.random(in: 0..<list.count, using: &rng)
        return list[idx]
    }

    private static let audioExtensions: Set<String> = ["wav", "m4a", "aiff", "caf", "mp3"]

    /// Scan `<root>/<category>/` folders for audio files.
    public static func scan(
        root: URL,
        contents: (URL) -> [URL] = {
            (try? FileManager.default.contentsOfDirectory(
                at: $0, includingPropertiesForKeys: nil)) ?? []
        }
    ) -> AudioLibrary {
        var map: [SoundCategory: [URL]] = [:]
        for cat in SoundCategory.allCases {
            let dir = root.appendingPathComponent(cat.rawValue)
            let files = contents(dir)
                .filter { audioExtensions.contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            if !files.isEmpty { map[cat] = files }
        }
        return AudioLibrary(clips: map)
    }
}
```

- [ ] **Step 4: Run, expect PASS.**

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/AudioLibrary.swift Tests/CoompanionCoreTests/AudioLibraryTests.swift
git commit -m "feat: AudioLibrary folder scan + selection"
```

---

## Task 11: ScreenGeometry (floor/bounds math)

**Files:**
- Create: `Sources/CoompanionCore/ScreenGeometry.swift`

- [ ] **Step 1: Write the failing test**

`Tests/CoompanionCoreTests/ScreenGeometryTests.swift`:
```swift
import Testing
import CoreGraphics
@testable import CoompanionCore

@Test func clampKeepsSpriteOnScreen() {
    // screen x in [0, 1000], sprite 128 wide → max origin 872.
    #expect(ScreenGeometry.clampX(-50, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000) == 0)
    #expect(ScreenGeometry.clampX(2000, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000) == 872)
    #expect(ScreenGeometry.clampX(400, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000) == 400)
}

@Test func offscreenDetection() {
    #expect(ScreenGeometry.isOffscreen(originX: -200, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000))
    #expect(ScreenGeometry.isOffscreen(originX: 1100, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000))
    #expect(!ScreenGeometry.isOffscreen(originX: 400, spriteWidth: 128, screenMinX: 0, screenMaxX: 1000))
}
```

- [ ] **Step 2: Run, expect FAIL.**

- [ ] **Step 3: Implement `ScreenGeometry.swift`**

```swift
import CoreGraphics

/// Pure geometry for keeping the pet on the floor strip of the main screen.
public enum ScreenGeometry {
    /// The pet's window origin Y sits on the bottom of the visible frame.
    public static func floorY(visibleFrameMinY: CGFloat) -> CGFloat {
        visibleFrameMinY
    }

    public static func clampX(_ x: CGFloat, spriteWidth: CGFloat,
                              screenMinX: CGFloat, screenMaxX: CGFloat) -> CGFloat {
        let maxOrigin = max(screenMinX, screenMaxX - spriteWidth)
        return min(max(x, screenMinX), maxOrigin)
    }

    public static func isOffscreen(originX: CGFloat, spriteWidth: CGFloat,
                                   screenMinX: CGFloat, screenMaxX: CGFloat) -> Bool {
        originX + spriteWidth < screenMinX || originX > screenMaxX
    }
}
```

- [ ] **Step 4: Run, expect PASS.**

- [ ] **Step 5: Commit**

```bash
git add Sources/CoompanionCore/ScreenGeometry.swift Tests/CoompanionCoreTests/ScreenGeometryTests.swift
git commit -m "feat: ScreenGeometry floor/bounds math"
```

**At this point `CoompanionCore` is complete and fully unit-tested. Run `swift test` — all suites green — before starting the body.**

---

## Task 12: Placeholder sprite sheet generator

The app needs *some* frames to run before the stylized-from-photos art exists. This tool renders a simple Mini-colored cat sheet + manifest with CoreGraphics. One code path (sheet-based); real art swaps in later.

**Files:**
- Create: `Tools/GeneratePlaceholderSheet.swift`

- [ ] **Step 1: Write the generator**

```swift
// Run with: swift Tools/GeneratePlaceholderSheet.swift
// Writes Sources/Coompanion/Resources/sprites/mini.png + manifest.json
import AppKit

let frame = 64, cols = 4, rows = 4
let size = NSSize(width: frame * cols, height: frame * rows)
let image = NSImage(size: size)
image.lockFocus()
NSColor.clear.set()
NSRect(origin: .zero, size: size).fill()

// Mini's palette
let orange = NSColor(calibratedRed: 0.93, green: 0.58, blue: 0.27, alpha: 1)
let white  = NSColor.white
let collar = NSColor(calibratedRed: 0.95, green: 0.78, blue: 0.10, alpha: 1)

func drawCat(in cell: NSRect, tailUp: Bool, eyesClosed: Bool) {
    let body = cell.insetBy(dx: 14, dy: 10)
    white.setFill(); NSBezierPath(ovalIn: body).fill()
    orange.setFill()
    NSBezierPath(ovalIn: NSRect(x: body.minX, y: body.midY, width: body.width, height: body.height/2)).fill()
    // ears
    let ear = NSBezierPath()
    ear.move(to: NSPoint(x: body.minX+6, y: body.maxY-4))
    ear.line(to: NSPoint(x: body.minX+12, y: body.maxY+8))
    ear.line(to: NSPoint(x: body.minX+18, y: body.maxY-4))
    ear.close(); orange.setFill(); ear.fill()
    // collar
    collar.setStroke()
    let c = NSBezierPath(); c.lineWidth = 3
    c.move(to: NSPoint(x: body.minX+8, y: body.minY+10))
    c.line(to: NSPoint(x: body.maxX-8, y: body.minY+10)); c.stroke()
    // eyes
    if !eyesClosed {
        NSColor.black.setFill()
        NSBezierPath(ovalIn: NSRect(x: body.midX-8, y: body.maxY-18, width: 5, height: 7)).fill()
        NSBezierPath(ovalIn: NSRect(x: body.midX+3, y: body.maxY-18, width: 5, height: 7)).fill()
    }
    // tail
    orange.setStroke()
    let t = NSBezierPath(); t.lineWidth = 5
    t.move(to: NSPoint(x: body.maxX-6, y: body.minY+6))
    t.line(to: NSPoint(x: body.maxX+6, y: tailUp ? body.maxY : body.minY+2))
    t.stroke()
}

for i in 0..<(cols*rows) {
    let col = i % cols, row = i / cols
    let cell = NSRect(x: col*frame, y: (rows-1-row)*frame, width: frame, height: frame)
    drawCat(in: cell, tailUp: i % 2 == 0, eyesClosed: i >= 12)
}
image.unlockFocus()

let tiff = image.tiffRepresentation!
let png = NSBitmapImageRep(data: tiff)!.representation(using: .png, properties: [:])!
let dir = "Sources/Coompanion/Resources/sprites"
try! FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
try! png.write(to: URL(fileURLWithPath: "\(dir)/mini.png"))

let manifest = """
{
  "frameSize": [64, 64],
  "states": {
    "idle":         { "frames": [0,1,0,1], "fps": 3, "loop": true },
    "walk":         { "frames": [2,3,2,3], "fps": 8, "loop": true },
    "sit":          { "frames": [4], "fps": 1, "loop": true },
    "sleep":        { "frames": [12,13], "fps": 1, "loop": true },
    "groom":        { "frames": [5,6,5], "fps": 4, "loop": true },
    "meow":         { "frames": [7,8,7], "fps": 6, "loop": false },
    "lookAtCursor": { "frames": [4], "fps": 1, "loop": true },
    "chase":        { "frames": [2,3,2,3], "fps": 12, "loop": true },
    "startled":     { "frames": [9,10], "fps": 8, "loop": false },
    "dragged":      { "frames": [11], "fps": 1, "loop": true },
    "falling":      { "frames": [11], "fps": 1, "loop": true }
  }
}
"""
try! manifest.write(toFile: "\(dir)/manifest.json", atomically: true, encoding: .utf8)
print("Wrote \(dir)/mini.png + manifest.json")
```

- [ ] **Step 2: Run the generator**

Run: `swift Tools/GeneratePlaceholderSheet.swift`
Expected: `Wrote Sources/Coompanion/Resources/sprites/mini.png + manifest.json`, and the two files exist.

- [ ] **Step 3: Verify**

Run: `ls -la Sources/Coompanion/Resources/sprites/`
Expected: `mini.png` and `manifest.json` present.

- [ ] **Step 4: Commit**

```bash
git add Tools/GeneratePlaceholderSheet.swift Sources/Coompanion/Resources/sprites
git commit -m "feat: placeholder sprite sheet generator + assets"
```

---

## Task 13: PetWindow (transparent always-on-top)

UI glue — verified by smoke checklist, not unit tests.

**Files:**
- Create: `Sources/Coompanion/PetWindow.swift`

- [ ] **Step 1: Implement `PetWindow.swift`**

```swift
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
```

- [ ] **Step 2: Verify it compiles**

Run: `swift build`
Expected: builds (the window isn't shown yet; wired in Task 17).

- [ ] **Step 3: Commit**

```bash
git add Sources/Coompanion/PetWindow.swift
git commit -m "feat: transparent always-on-top PetWindow"
```

---

## Task 14: PetScene (SpriteKit render + motion + gravity)

**Files:**
- Create: `Sources/Coompanion/PetScene.swift`

- [ ] **Step 1: Implement `PetScene.swift`**

```swift
import SpriteKit
import CoompanionCore

/// Renders the cat from a sprite sheet, walks it toward a target x,
/// and applies gravity while falling. Reports landing back to the app.
final class PetScene: SKScene {
    private let sprite = SKSpriteNode()
    private var sheet: SKTexture?
    private var manifest: AnimationManifest?
    private var currentState: PetState = .idle
    private var targetX: CGFloat?           // window-screen x to walk toward
    private var facingLeft = false
    private var velocityY: CGFloat = 0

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
        t.filteringMode = .nearest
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

    func beginFalling() { velocityY = 0; play(state: .falling) }

    override func update(_ currentTime: TimeInterval) {
        // Walking: nudge the window toward targetX, stop when close.
        if let tx = targetX {
            let dx: CGFloat = facingLeft ? -3 : 3
            onWalkStep?(dx)
            if abs(tx) < 3 { targetX = nil }   // tx is a remaining-delta; see controller
        }
        // Gravity handled by the window controller (needs screen floor); scene
        // just signals state. Landing is detected in AppCoordinator.
    }
}
```

Note: actual gravity/floor needs screen coordinates the scene doesn't own, so the **AppCoordinator** drives falling (Task 17). The scene owns frame animation + facing only. `onWalkStep` emits a per-frame x delta the coordinator applies to the window, clamped via `ScreenGeometry`.

- [ ] **Step 2: Verify it compiles** — `swift build`

- [ ] **Step 3: Commit**

```bash
git add Sources/Coompanion/PetScene.swift
git commit -m "feat: PetScene sprite-sheet animation + facing"
```

---

## Task 15: InputController (cursor/click/drag → InputEvent)

**Files:**
- Create: `Sources/Coompanion/InputController.swift`

- [ ] **Step 1: Implement `InputController.swift`**

```swift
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
        // Cursor position everywhere (no permission needed for location).
        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.cursorMoved()
        }
        // Clicks/drags that land on the window when it's interactive.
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
        // Interactive only when the cursor is over the window (her body).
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
```

- [ ] **Step 2: Verify it compiles** — `swift build`

- [ ] **Step 3: Commit**

```bash
git add Sources/Coompanion/InputController.swift
git commit -m "feat: InputController cursor/click/drag + click-through"
```

---

## Task 16: LocalController (tick + event forwarding) + AudioPlayer

**Files:**
- Create: `Sources/Coompanion/LocalController.swift`
- Create: `Sources/Coompanion/AudioPlayer.swift`

- [ ] **Step 1: Implement `LocalController.swift`**

```swift
import Foundation
import CoompanionCore

/// Drives the brain: a timer for autonomous ticks + a path for input events.
/// This is the ONLY unit an AIController would replace.
final class LocalController {
    private let brain: BehaviorBrain
    private var timer: Timer?
    var onCommands: (([Command]) -> Void)?

    init(brain: BehaviorBrain) { self.brain = brain }

    func start(tickInterval: TimeInterval = 2.5) {
        timer = Timer.scheduledTimer(withTimeInterval: tickInterval,
                                     repeats: true) { [weak self] _ in
            guard let self else { return }
            self.onCommands?(self.brain.tick())
        }
    }

    func handle(_ event: InputEvent) {
        onCommands?(brain.handle(event))
    }

    func pause() { timer?.invalidate(); timer = nil }
    func resume() { if timer == nil { start() } }
}
```

- [ ] **Step 2: Implement `AudioPlayer.swift`**

```swift
import AVFoundation
import CoompanionCore

/// Plays a random clip from the requested category. No-op if the folder is empty.
final class AudioPlayer {
    private let library: AudioLibrary
    private var rng: any RandomNumberGenerator
    private var active: [AVAudioPlayer] = []

    init(library: AudioLibrary, rng: any RandomNumberGenerator) {
        self.library = library
        self.rng = rng
    }

    func play(_ category: SoundCategory) {
        guard let url = library.pick(category, using: &rng),
              let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.prepareToPlay()
        player.play()
        active.append(player)
        active.removeAll { !$0.isPlaying }
    }
}
```

- [ ] **Step 3: Verify it compiles** — `swift build`

- [ ] **Step 4: Commit**

```bash
git add Sources/Coompanion/LocalController.swift Sources/Coompanion/AudioPlayer.swift
git commit -m "feat: LocalController tick loop + AudioPlayer"
```

---

## Task 17: AppCoordinator + main.swift — assemble the running app

**Files:**
- Create: `Sources/Coompanion/AppCoordinator.swift`
- Modify: `Sources/Coompanion/main.swift`

- [ ] **Step 1: Implement `AppCoordinator.swift`**

```swift
import AppKit
import SpriteKit
import CoompanionCore

final class AppCoordinator: NSObject, NSApplicationDelegate {
    private let windowSize = NSSize(width: 128, height: 128)
    private var window: PetWindow!
    private var scene: PetScene!
    private var input: InputController!
    private var controller: LocalController!
    private var audio: AudioPlayer!
    private var statusItem: NSStatusItem!

    private var fallingVelocity: CGFloat = 0
    private var floorY: CGFloat = 0
    private var displayTimer: Timer?
    private var isFalling = false

    func applicationDidFinishLaunching(_ note: Notification) {
        // --- assets ---
        let resources = Bundle.module.resourceURL!
        let spritesDir = resources.appendingPathComponent("Resources/sprites")
        let soundsDir  = resources.appendingPathComponent("Resources/sounds")
        let manifest = (try? AnimationLibrary.loadManifest(
            userURL: userOverride("sprites/manifest.json"),
            bundledURL: spritesDir.appendingPathComponent("manifest.json")))
        let sheetURL = spritesDir.appendingPathComponent("mini.png")
        let sheet = NSImage(contentsOf: sheetURL).map { SKTexture(image: $0) }

        // --- window + scene ---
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

        // --- audio ---
        let lib = AudioLibrary.scan(root: soundsDir)
        audio = AudioPlayer(library: lib, rng: SeededGenerator(seed: UInt64(Date().timeIntervalSince1970)))

        // --- brain + controllers ---
        let brain = BehaviorBrain(rng: SeededGenerator(seed: UInt64.random(in: 0...UInt64.max)))
        controller = LocalController(brain: brain)
        controller.onCommands = { [weak self] in self?.apply($0) }

        input = InputController(window: window)
        input.onEvent = { [weak self] in self?.controller.handle($0) }

        scene.onWalkStep = { [weak self] dx in self?.stepWindow(dx: dx) }
        scene.onLanded = { [weak self] in self?.controller.handle(.landed) }

        controller.start()
        input.start()
        startDisplayLoop()
        setupMenu()
        observeSystem()
    }

    // MARK: - command sink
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

    // MARK: - window motion
    private func stepWindow(dx: CGFloat) {
        guard let screen = NSScreen.main, !isFalling else { return }
        var o = window.frame.origin
        o.x = ScreenGeometry.clampX(o.x + dx, spriteWidth: windowSize.width,
                                    screenMinX: screen.visibleFrame.minX,
                                    screenMaxX: screen.visibleFrame.maxX)
        window.setFrameOrigin(o)
    }

    private func startDisplayLoop() {
        displayTimer = Timer.scheduledTimer(withTimeInterval: 1.0/60.0,
                                            repeats: true) { [weak self] _ in
            self?.applyGravity()
        }
    }

    private func applyGravity() {
        guard isFalling else { return }
        fallingVelocity += 0.8
        var o = window.frame.origin
        o.y -= fallingVelocity
        if o.y <= floorY {
            o.y = floorY
            isFalling = false
            window.setFrameOrigin(o)
            scene.onLanded?()
        } else {
            window.setFrameOrigin(o)
        }
    }

    // MARK: - menu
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
        self.laserItem = laser
    }

    private weak var laserItem: NSMenuItem?
    private var laserOn = false

    @objc private func menuSleep() { controller.handle(.menu(.sleep)) }
    @objc private func menuCome()  { controller.handle(.menu(.comeHere)) }
    @objc private func menuLaser() {
        laserOn.toggle()
        laserItem?.state = laserOn ? .on : .off
        controller.handle(.laserMode(laserOn))
    }

    // MARK: - system
    private func observeSystem() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.screensDidSleepNotification,
                       object: nil, queue: .main) { [weak self] _ in
            self?.controller.pause(); self?.displayTimer?.invalidate(); self?.displayTimer = nil
        }
        nc.addObserver(forName: NSWorkspace.screensDidWakeNotification,
                       object: nil, queue: .main) { [weak self] _ in
            self?.controller.resume(); self?.startDisplayLoop()
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in self?.recomputeFloor() }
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
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
        return base?.appendingPathComponent("Coompanion/\(rel)")
    }
}
```

- [ ] **Step 2: Replace `main.swift`**

```swift
import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)        // menubar app, no Dock icon
let delegate = AppCoordinator()
app.delegate = delegate
app.run()
```

- [ ] **Step 3: Build**

Run: `swift build`
Expected: builds with no errors.

- [ ] **Step 4: Commit**

```bash
git add Sources/Coompanion/AppCoordinator.swift Sources/Coompanion/main.swift
git commit -m "feat: AppCoordinator assembles window/scene/brain/input/audio"
```

---

## Task 18: Build script → runnable `.app`, and smoke test

**Files:**
- Create: `scripts/build-app.sh`

- [ ] **Step 1: Write `scripts/build-app.sh`**

```bash
#!/bin/bash
set -euo pipefail
CONFIG="${1:-debug}"
swift build -c "$CONFIG"
BIN=".build/$CONFIG"
APP="Coompanion.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Coompanion" "$APP/Contents/MacOS/Coompanion"
# SwiftPM emits resources as a bundle next to the binary.
if [ -d "$BIN/Coompanion_Coompanion.bundle" ]; then
  cp -R "$BIN/Coompanion_Coompanion.bundle" "$APP/Contents/Resources/"
fi
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Coompanion</string>
  <key>CFBundleIdentifier</key><string>com.mini.coompanion</string>
  <key>CFBundleExecutable</key><string>Coompanion</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
</dict>
</plist>
PLIST
echo "Built $APP"
```

- [ ] **Step 2: Make executable + run the full test suite first**

Run: `chmod +x scripts/build-app.sh && swift test`
Expected: all `CoompanionCore` suites pass.

- [ ] **Step 3: Build the app bundle**

Run: `./scripts/build-app.sh`
Expected: `Built Coompanion.app`.

- [ ] **Step 4: Launch and run the manual smoke checklist**

Run: `open Coompanion.app`

Verify by observation:
- [ ] A cat sprite appears at the bottom of the main screen; a 🐱 menubar item is present; no Dock icon.
- [ ] She idles/animates and changes behavior over time (wait ~10–20s; states shift).
- [ ] Clicks on empty desktop/other apps pass through (click-through works); only clicking *her* reacts.
- [ ] Dragging her picks her up; releasing drops her with gravity to the floor, then she sits.
- [ ] Cursor movement makes her face the cursor.
- [ ] Menubar → "Come here" walks her toward the last cursor x; "Sleep" puts her to sleep; "Laser mode" toggles chase (she follows the cursor); "Quit" exits.
- [ ] She survives a resolution/monitor change (toggle display scaling) — repositions to the floor, not off-screen.

If sounds folders are empty, audio is silently skipped (expected in v1).

- [ ] **Step 5: Commit**

```bash
git add scripts/build-app.sh
git commit -m "feat: build-app.sh wraps executable into Coompanion.app"
```

---

## Done — what shipped

A runnable `Coompanion.app`: a sprite of Mini roaming the screen floor, animating by a tested state machine, reacting to clicks/drags/cursor, with a menubar control and swappable assets — and a `LocalController`→`BehaviorBrain` command seam ready for the Phase 3 `AIController`.

**Deferred to later phases (designed-for, not built):** window-climbing (Accessibility), screen-awareness / "cat's lens" (Screen Recording), AI driver, alpha-precise hit-testing (v1 uses bounding-box), real stylized-from-photos sprite sheet + real Mini sounds (drop into the same manifest/folder layout).
