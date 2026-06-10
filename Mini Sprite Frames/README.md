# Mini — Final Sprite Frames

30 frames, all 1254×1254 transparent PNGs, serially numbered.
Composited into the app's sprite sheet with:
`swift Tools/CompositeSheet.swift "Mini Sprite Frames" Sources/Coompanion/Resources/sprites/mini.png`

## Animation groups

| Frames | Animation | Notes |
|--------|-----------|-------|
| 00–01 | Idle | 00 stand, 01 blink. Loop 00↔01 |
| 02–07 | Walk | 6-frame slow walk cycle (generated per WALK-PROMPTS.md) |
| 08–11 | Run | 4-frame run loop (used by chase) |
| 12–17 | Jump | crouch → leap → midair → apex → landing → landed |
| 18–19 | Sit | sit variants |
| 20–21 | Groom | shoulder lick, paw lick |
| 22 | Meow / yawn | sitting, mouth open |
| 23 | Startled | arched back, puffed tail |
| 24–25 | Sleep | curled loop |
| 26–29 | Wake | drowsy → sphinx → sit up → stretch, then back to 00 |

Sleep→wake chain: 25 → 26 → 27 → 28 → 29 → 00.

## Source mapping

| Final | Source |
|-------|--------|
| 00-idle-1 | Frame0 |
| 01-idle-2-blink | Frame1 |
| 02–07 walk-1..6 | generated from WALK-PROMPTS.md prompts (background removed) |
| 08..11-run-1..4 | run-01..04 (generated) |
| 12-jump-1-crouch | jump-01 (generated) |
| 13-jump-2-leap | jump-02 (generated) |
| 14-jump-3-midair | jump-03 (generated) |
| 15-jump-4-apex | Frame11 |
| 16-jump-5-landing | jump-04 (generated) |
| 17-jump-6-landed | Frame10 |
| 18-sit-1 | Frame4 |
| 19-sit-2 | Frame7 |
| 20-groom-1-shoulder | Frame5 |
| 21-groom-2-paw | Frame6 |
| 22-meow-yawn | Frame8 |
| 23-startled | Frame9 |
| 24-sleep-1 | Frame12 |
| 25-sleep-2 | Frame13 |
| 26..29-wake-1..4 | wake-01..04 (generated) |
