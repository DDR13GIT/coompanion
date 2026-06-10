# Mini — Slow Walk Cycle: Generation Prompts

6 frames for a relaxed, slow-paced cat walk. Generate each frame with the
master prompt + that frame's pose description. Save over the existing
`02-walk-1.png` … `07-walk-6.png` placeholders, then rebuild the sheet:

```
swift Tools/CompositeSheet.swift "Mini Sprite Frames" Sources/Coompanion/Resources/sprites/mini.png
```

Played at 4 fps in order 02→03→04→05→06→07→loop.

---

## Master prompt (prepend to every frame prompt)

> A cute cartoon cat character named Mini: an orange-and-white tabby with
> orange mackerel stripes on the back, tail and head, white chest, belly,
> muzzle and lower legs, large amber eyes, pink inner ears, and a golden-yellow
> collar with a small gold bell. Clean 2D vector-cartoon style with smooth
> dark-brown outlines and soft cel shading, exactly matching the reference
> image (frame 00-idle-1.png). Full body, strict side view facing RIGHT,
> whole cat fully in frame. Transparent background, no shadow on the ground,
> no props. Square image, 1254×1254 pixels.
>
> The cat is walking SLOWLY — a calm, lazy stroll, NOT trotting or running.
> Rules for every frame: the spine and head stay almost level (no bounce),
> at least three paws are on or near the ground at all times, steps are short,
> the tail is relaxed in a gentle upward curve, ears neutral, eyes calm and
> half-interested. Leg positions must follow the pose description exactly.

Consistency tips:
- Use 00-idle-1.png as a style/character reference image if your tool supports it.
- Keep the cat the same size and position in the canvas across all 6 frames
  (the compositor centers each image, but consistent margins avoid jitter).
- Same line weight, palette, and eye design in every frame.

---

## Frame prompts

A real cat walks with a 4-beat lateral-sequence gait. These 6 frames cover one
full stride: frames 2–4 mirror frames 5–7 with left/right legs swapped.

### 02-walk-1 — contact (left side leading)
> Pose: LEFT front paw planted firmly on the ground stretched slightly forward;
> RIGHT front paw on the ground under the chest, about to lift. RIGHT hind paw
> planted forward under the belly; LEFT hind paw trailing behind, toes still
> touching the ground. Weight settled, body level, calm expression.

### 03-walk-2 — push-off (right front lifting)
> Pose: body has glided forward over the planted LEFT front paw. RIGHT front
> paw lifted a few centimeters off the ground, folded softly at the wrist,
> beginning to swing forward. RIGHT hind paw planted; LEFT hind paw lifting
> at the toes. Three paws grounded, motion is gentle.

### 04-walk-3 — passing (right front mid-swing)
> Pose: RIGHT front paw in mid-air swinging past the planted LEFT front leg,
> paw relaxed and hanging. LEFT hind paw in a low forward swing close to the
> ground; RIGHT hind paw planted and carrying the rear. Body still level,
> stride small.

### 05-walk-4 — contact, mirrored (right side leading)
> Pose: exact mirror of frame 02. RIGHT front paw planted firmly stretched
> slightly forward; LEFT front paw on the ground under the chest about to
> lift. LEFT hind paw planted forward under the belly; RIGHT hind paw trailing
> behind, toes touching. Weight settled, body level.

### 06-walk-5 — push-off, mirrored (left front lifting)
> Pose: exact mirror of frame 03. Body glided forward over the planted RIGHT
> front paw. LEFT front paw lifted slightly, folded at the wrist, starting to
> swing forward. LEFT hind paw planted; RIGHT hind paw lifting at the toes.

### 07-walk-6 — passing, mirrored (left front mid-swing)
> Pose: exact mirror of frame 04. LEFT front paw in mid-air swinging past the
> planted RIGHT front leg. RIGHT hind paw in a low forward swing near the
> ground; LEFT hind paw planted carrying the rear. Body level, relaxed.

---

## After generating

1. Background-remove if the tool didn't output transparency (must be RGBA PNG).
2. Overwrite `02-walk-1.png` … `07-walk-6.png` in this folder (exact names).
3. Rebuild the sheet with the CompositeSheet command at the top of this file.
4. Relaunch the app — walk plays the new frames at 4 fps.
