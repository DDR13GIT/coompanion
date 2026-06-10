# Coompanion — How It Works

Coompanion is a desktop pet: a small cartoon cat (Mini) that lives on your
macOS screen. She idles, blinks, strolls around, sits, grooms, naps, meows,
gets startled when clicked, can be picked up and dropped with the mouse, and
chases the cursor in "laser mode". This document explains, in plain English,
how the app actually works and what every part of the project does.

## The big idea

There is no app window in the usual sense. **The cat *is* a window** — a
small (128×128), borderless, fully transparent, always-on-top window that
draws nothing but the cat sprite. Moving the cat across your screen means
literally moving that window. Because the window is transparent and
click-through by default, it feels like a creature walking over your desktop
rather than an app floating above it.

Inside that window, a SpriteKit scene flips through frames cut from a single
big sprite-sheet image, the same way a flip-book works.

## The loop that drives everything

The app is a small feedback loop between a "brain" (pure decision logic) and
a "body" (the window, the renderer, the speaker):

1. **Every 2.5 seconds** a timer (`LocalController`) asks the brain
   (`BehaviorBrain`) to take a turn.
2. The brain looks at its current state (say, `idle`), rolls weighted dice
   over a table of allowed next states (`TransitionTable`) — maybe 35% sit,
   ~17% walk, 18% groom… — and picks one.
3. The brain doesn't *do* anything itself. It emits **Commands** — small,
   abstract instructions like `playState(.walk)`, `moveTo(point)`,
   `playSound(.meow)`.
4. `AppCoordinator` (the app's assembler/conductor) receives those commands
   and routes them to the body: the scene plays the matching animation, the
   audio player plays a sound, a walk target is set.
5. **Sixty times per second** a display timer asks the scene "how far should
   the cat move this frame?" (`walkStep`) and nudges the window by that much.
   Velocity eases in and out so walks start and stop smoothly, and the
   leg-animation speed is synced to ground speed so the paws don't "skate".

User input (clicks, drags, cursor movement) bypasses the dice entirely:
`InputController` turns raw mouse events into `InputEvent`s, and the brain
handles those immediately — a click always startles, a drag always picks the
cat up.

### The walking line ("roam line")

The cat only ever walks **horizontally**, along an invisible line. At launch
that line is the bottom edge of the screen. When you drag the cat and drop
her somewhere, *that height becomes the new line*: every future destination —
autonomous wandering, "Come here", even laser chasing — has its Y coordinate
pinned to it. The brain's `roamBounds` is literally a zero-height rectangle.
This is deliberate: a cat that drifts vertically around your screen feels
invasive; one that paces a shelf you chose for her doesn't.

## Why the brain/body split?

`CoompanionCore` (the brain side) imports no UI frameworks at all — just
geometry types. That makes it fully unit-testable without launching an app,
and it means the decision-maker is swappable: anything that can emit
`Command`s (a future AI driver, a network puppeteer) can drive the same cat.
`LocalController` is intentionally the *only* class you'd replace to do that.

## Project layout

```
Sources/CoompanionCore/   the brain — pure logic, no AppKit/SpriteKit
Sources/Coompanion/       the body — window, rendering, input, audio
Tools/                    asset-pipeline scripts (run manually)
Tests/CoompanionTests/    home-grown test harness (swift run CoompanionTests)
Mini Sprite Frames/       source art: one PNG per animation frame
scripts/build-app.sh      wraps the built executable into Coompanion.app
```

### Sources/CoompanionCore — the brain

| File | What it does |
|------|--------------|
| `PetState.swift` | The 13 things the cat can be doing: idle, walk, sit, sleep, wake, groom, meow, lookAtCursor, chase, startled, dragged, falling, land. |
| `Command.swift` | The brain's output vocabulary (`playState`, `moveTo`, `lookAt`, `playSound`), the world's input vocabulary (`InputEvent`: click, drag, cursor moved, menu picks…), sound categories. |
| `BehaviorBrain.swift` | The only stateful decision-maker. `tick()` = autonomous turn (roll dice, maybe pick a wander destination inside `roamBounds`). `handle(event)` = immediate reaction to input. Emits Commands, never touches UI. |
| `TransitionTable.swift` | The personality's skeleton: for each state, the list of allowed next states with weights (e.g. from `idle`: sit 0.35, walk ~0.17, groom 0.18…). Also the weighted-random picker. Tweak these numbers to change how busy the cat is. |
| `PersonalityConfig.swift` | Knobs that bias the weights: energy, clinginess, talkativeness, idle timeout. |
| `ScreenGeometry.swift` | Pure math helpers: clamp a window position onto the screen, compute the floor Y, detect off-screen. |
| `AnimationManifest.swift` | Loads `manifest.json` (which sheet frames belong to which state, at what fps, looping or not), preferring a user-override file. |
| `SpriteSheetSlicer.swift` | Math that converts "frame N" into the right rectangle inside the sprite-sheet texture (6 columns, row-major, top-left = 0). |
| `AudioLibrary.swift` | Scans a sounds folder into categories (meow/purr/chirp/startle) so one can be picked at random per category. |
| `SeededGenerator.swift` | Deterministic random-number generator — same seed, same behavior. This is what makes brain tests reproducible. |

### Sources/Coompanion — the body

| File | What it does |
|------|--------------|
| `main.swift` | Entry point: makes the NSApplication, installs `AppCoordinator` as delegate. |
| `AppCoordinator.swift` | The conductor. Builds everything at launch (window, scene, brain, input, audio, menu-bar item), loads assets (preferring `~/Library/Application Support/Coompanion/` overrides so you can swap art/sounds without rebuilding), runs the 60 fps movement loop, applies brain Commands, keeps the roam line anchored, pauses on screen sleep. |
| `PetWindow.swift` | The transparent, borderless, always-on-top, click-through-by-default window that is the cat. |
| `PetScene.swift` | The renderer. Slices the sheet into textures, plays state animations (falls back to a magenta square if art is missing), eases the walk velocity, faces the cat left/right, syncs leg-cycle speed to ground speed. |
| `InputController.swift` | Translates raw mouse events into `InputEvent`s. Global monitor for cursor position; local monitor for click vs drag on the cat. Also toggles click-through: the window only accepts mouse events while the cursor is over the cat. |
| `LocalController.swift` | The 2.5 s tick timer + the event pipe into the brain. The single seam where an AI driver would plug in. |
| `AudioPlayer.swift` | Plays a random sound from the requested category. |

### Assets and the sprite pipeline

The cat's art lives twice:

1. **Source of truth**: `Mini Sprite Frames/` — one 1254×1254 transparent PNG
   per frame, named `NN-description.png` (00–29). `README.md` there maps
   frames to animations; `WALK-PROMPTS.md` holds the image-generation prompts
   for the walk cycle.
2. **What the app ships**: `Sources/Coompanion/Resources/sprites/mini.png`,
   a single 6-column sprite sheet of 512×512 cells, plus `manifest.json`
   describing which frame indices make up each animation and at what fps.

To go from 1 to 2, run:

```
swift Tools/CompositeSheet.swift "Mini Sprite Frames" Sources/Coompanion/Resources/sprites/mini.png
```

(`Tools/GeneratePlaceholderSheet.swift` exists from before real art landed —
it draws colored placeholder frames.)

At runtime, both the manifest and the sheet (and sounds) can be overridden by
dropping files into `~/Library/Application Support/Coompanion/sprites/` (or
`sounds/`) — no rebuild needed.

### Tests

`Tests/CoompanionTests` is a small hand-rolled harness (no XCTest): each file
registers named closures with a `TestRunner`, `main.swift` runs them all.
Run with `swift run CoompanionTests`. Because the brain is pure and the RNG
is seeded, behavior tests are exact: "with seed 1, a click must land in
`startled` and play the startle sound."

### Building the app

```
swift build                      # compile
swift run CoompanionTests        # run the test suite
scripts/build-app.sh             # wrap the executable into Coompanion.app
```
