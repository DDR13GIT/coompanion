# Coompanion — Desktop Companion Cat (Mini)

**Date:** 2026-06-07
**Status:** Approved design — v1 (Phase 1)
**Platform:** macOS 26 (Apple Silicon), Swift 6.3, SwiftPM

## Summary

A macOS desktop pet: a stylized sprite of the user's cat (Mini — orange/white,
yellow bell collar) that roams the bottom of the screen, floats above other apps,
animates with character, meows on a timer, follows the cursor, and can be played
with (drag, click-react, laser mode). v1 ships zero AI but is architected so an
AI driver drops in later at a single seam.

## Scope

**v1 (this spec):** delightful autonomous pet. No AI. No screen capture. No
special permissions.

**Deferred phases (not built now, but designed for):**
- Phase 1.5 — window-climbing (perch on real app window edges). Needs Accessibility.
- Phase 2 — screen-awareness ("cat's lens"). Needs Screen Recording.
- Phase 3 — AI driver: screen → AI → behavior commands. Drops into the controller seam.

## Locked Decisions

- **Stack:** Swift 6.3 + AppKit + SpriteKit, built with **SwiftPM** (no full Xcode
  installed — command-line tools only). Executable wrapped into a `.app` bundle
  with a generated `Info.plist`.
- **Sprite art:** stylized-from-photos. An image model turns Mini's photos into a
  consistent sprite sheet. Art pipeline is the one task outside the codebase.
- **Roaming:** floor-dweller. Lives on the bottom of the main screen.
- **Interaction:** full toy — drag+drop, click-react, laser/treat mode, cursor-chase,
  right-click menu, ambient cursor-tracking.
- **Sound:** swappable audio folder, generic clips bundled for v1, context-aware.

## Architecture

**App shell:** menubar app (`NSStatusItem`), no Dock icon (`LSUIElement`).

**The cat = a small borderless transparent always-on-top `NSWindow`** (~128×128)
that moves around the screen (Shimeji-style — the window *is* the cat). On every
Space, floats above normal apps.

**Rendering:** SpriteKit scene in a transparent `SKView` inside that window. Gives
frame-animation, gravity (drop after pickup), particle effects (laser dot).

**Brain/body split:**
- **Body** — windows, scene, audio, input. Knows *how* to render/move/play.
- **`BehaviorBrain`** — pure-logic state machine. Decides *what* she does. Emits
  commands (`goToState`, `moveTo`, `lookAt`, `play`). No AppKit deps → unit-testable.

**The AI seam:** v1 ships a `LocalController` (timers + weighted-random + input)
that drives the brain. Phase 3's `AIController` emits the **same commands** at the
**same seam** — no rewrite. The whole app is built around one controller→brain
interface from day one.

## Components

| Unit | Job | Depends on |
|---|---|---|
| `AppCoordinator` | Lifecycle, menubar `NSStatusItem`, right-click menu, wiring | all |
| `PetWindow` | Transparent always-on-top window: level, all-Spaces, click-through toggle | AppKit |
| `PetScene` | SpriteKit — play animations, move sprite, gravity/drop, laser particle | AnimationLibrary |
| `AnimationLibrary` | Load sprite sheet + JSON manifest (state→frames/fps/loop), user-folder fallback | filesystem |
| `BehaviorBrain` | Pure state machine — current state, transitions, command emission | nothing (pure) |
| `LocalController` | Drive brain: tick timer + weighted-random + input events | BehaviorBrain |
| `InputController` | Global cursor position, click/drag hit-test on sprite, right-click | AppKit |
| `AudioPlayer` | Load swappable sound folders, play context-aware clip | AVFoundation |

## Data Flow

```
cursor move / click / drag          tick timer (~10Hz)
        │                                  │
        ▼                                  ▼
  InputController ──events──►  LocalController ──►  BehaviorBrain
                                                        │ emits commands
                          ┌─────────────────────────────┼───────────────┐
                          ▼                              ▼               ▼
                      PetScene                     PetWindow         AudioPlayer
                  (play anim, move,            (reposition,        (meow/purr/
                   gravity, laser)              click-through)       chirp)
```

Brain never touches AppKit. Body never decides behavior. Controller is the only
unit that changes when AI lands.

## Behavior State Machine

**States** (each maps to an animation):
`idle` · `walk` · `sit` · `sleep` · `groom` · `meow` · `lookAtCursor` · `chase` ·
`startled` · `dragged` · `falling`

**Autonomous transitions** (LocalController tick): weighted-random from current
state's allowed next-states. Weights *are* the personality — one data table.
Example from `idle`: sit 30%, walk 25%, groom 15%, sleep 10%, meow 10%, idle 10%.

**Event interrupts** (override autonomous):
- click → `startled` → `meow`
- drag → `dragged`; drop → `falling` → land → `sit`
- laser mode on → `chase`
- cursor lingers near her → `lookAtCursor`

**Personality knobs** (config struct): `energy`, `clinginess`, `talkativeness`,
`idleTimeout`.

**Context-aware sound** wired to state: `chase`→chirp, `sit` near cursor/petted→purr,
random `meow` on talkativeness timer, `startled`→sharp meow.

**Look-at-cursor:** ambient overlay on most states — facing (sprite flip) + head/eye
frames orient toward cursor x. Full state only when she stops to stare.

**Seedable RNG:** brain takes an injectable RNG → deterministic transition tests.

## Window Mechanics + Permissions

- Window: borderless, `backgroundColor = .clear`, `isOpaque = false`,
  `hasShadow = false`. Level `.statusBar`/`.floating` (tunable).
  `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]`.
- **Click-through:** default `ignoresMouseEvents = true` (clicks fall through). A
  global `NSEvent.addGlobalMonitorForEvents(.mouseMoved)` tracks the cursor; when it
  enters her **opaque sprite pixels** (alpha hit-test, not bounding box), flip to
  `false` so she's grabbable; flip back on exit.
- **Drag/drop:** `mouseDown` on sprite → `dragged`, window follows cursor; `mouseUp`
  → `falling`, SpriteKit gravity to floor → `sit`.
- **Floor + bounds:** floor = bottom of `screen.visibleFrame` (above Dock); horizontal
  bounds = main screen width. Recompute on `didChangeScreenParametersNotification`;
  if off-screen, snap to nearest floor. v1 = main screen only.
- **Laser mode:** menu toggle → particle dot at cursor, brain enters `chase`, pursues
  cursor x until off.
- **Right-click menu:** Sleep · Come here · Laser mode · Hide · Quit.
- **Permissions:** v1 needs **none** (cursor location + mouse-move observation are free;
  no capture). Phase 1.5 → Accessibility. Phase 2 → Screen Recording. Clean install,
  no scary prompts.
- **Battery:** pause tick + animations on screen lock / display sleep (`NSWorkspace`
  notifications). 24/7 pet idles cheap.

## Assets

Bundled defaults ship in the app; user override folder at
`~/Library/Application Support/Coompanion/`. `AnimationLibrary` checks user folder
first, falls back to bundled.

```
assets/
  sprites/
    mini.png           # sprite sheet (grid of frames)
    manifest.json      # state → {frames, fps, loop, flip-ok}
  sounds/
    meow/   *.wav|m4a   # random pick from folder
    purr/   *.wav
    chirp/  *.wav
    startle/ *.wav
```

**Manifest example:**
```json
{
  "frameSize": [64, 64],
  "states": {
    "idle":  { "frames": [0,1,2,1], "fps": 4, "loop": true },
    "walk":  { "frames": [8,9,10,11], "fps": 8, "loop": true },
    "meow":  { "frames": [16,17,16], "fps": 6, "loop": false },
    "sleep": { "frames": [24,25], "fps": 1, "loop": true }
  }
}
```

For v1, a placeholder sprite sheet (simple shapes in Mini's colors) ships so the app
runs end-to-end before the stylized-from-photos art is ready. Real art swaps in via
the same grid + manifest, zero code change.

## Error Handling

- Missing/corrupt manifest or sheet → bundled default → if that fails, magenta
  placeholder box + log. Never crash.
- Missing sound folder → silent for that category, log once.
- Screen params change → recompute floor/bounds; off-screen → snap to nearest floor.
- Fullscreen app hides her → acceptable v1; reappears on exit.
- User asset folder absent → created lazily, defaults used.

## Testing

- **Unit (real coverage):** `BehaviorBrain` transitions w/ seeded RNG (deterministic
  sequences); `AnimationLibrary` manifest parse + fallback; `AudioPlayer` clip
  selection; floor/bounds math.
- **Manual smoke checklist:** transparent + click-through; drag/drop+gravity; walk
  stays on floor; laser chase; menu actions; survives monitor unplug; idles cheap on
  lock.
- UI stays thin (dumb renderer) so logic lives in tested units.

## Build & Packaging

- SwiftPM package: executable target `Coompanion`, library target `CoompanionCore`
  (brain + controllers + asset/audio logic, pure-ish for tests), test target.
- No full Xcode → a build script wraps the SwiftPM executable into `Coompanion.app`
  with generated `Info.plist` (`LSUIElement = true`, bundle id, resources copied).
- `swift build` + `swift test` for the loop; package script produces the runnable
  `.app`.
