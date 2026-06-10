# Coompanion 🐱

> My cat Minnie lives on my Mac now.

Coompanion is a macOS desktop companion app — a small animated cat that lives
on your screen, walks across your windows, naps, grooms herself, gets startled
when you click her, and can be picked up and placed wherever you want. She
stays out of your way, but she's always there.

This started as a personal project because I wanted my real cat, Minnie, with
me all the time — even when I'm at my desk. So I built a tiny digital version
of her that lives on my desktop.

---

## What she does right now

- **Wanders** — walks back and forth along whatever horizontal line you drop
  her on (a shelf she found, an edge you chose)
- **Idles** — blinks, sits, grooms, naps, looks around
- **Reacts** — gets startled when you click her, chases your cursor in laser
  mode (try the menu bar)
- **Follows you** — drag her anywhere; she'll make that height her new home
  base and pace there from then on
- **Makes noise** — meows, purrs, chirps at random moments
- **Stays out of the way** — transparent, click-through window; you only
  interact with her when you mean to

---

## The long game

This app is a living side-project. The end goal is to make Minnie genuinely
useful — not just cute.

**Planned milestones:**

- [ ] **Context-aware behaviour** — Minnie reacts to what you're doing: she
  celebrates when you ship code, nudges you when you've been staring at the
  same file for an hour, reminds you about meetings
- [ ] **AI-powered personal assistant** — she can answer questions, summarise
  your clipboard, remind you of things you told her earlier, all through a
  small chat bubble you summon with a hotkey
- [ ] **Agent integration** — plug in any AI agent (OpenAI, Claude, local
  models) and Minnie becomes its face. The architecture is intentionally
  split so the "brain" is swappable — you bring the intelligence, she
  provides the presence
- [ ] **Open agent protocol** — eventually ship an open plugin interface so
  anyone can hook their own agent (a productivity bot, a code reviewer, a
  daily standup assistant) into Minnie and distribute it as a companion
  extension

The dream: you download Coompanion, pick your cat's personality, plug in
your favourite AI agent, and you have a desktop companion that's both
delightful to look at and genuinely helpful.

---

## Build and run

**Requirements:** macOS 14+, Xcode Command Line Tools or Xcode

```bash
# Clone
git clone https://github.com/DDR13GIT/coompanion.git
cd coompanion

# Run tests
swift run CoompanionTests

# Build a proper .app bundle
bash scripts/build-app.sh

# Launch
open Coompanion.app
```

---

## Customise

You can swap Minnie's art and sounds without recompiling. Drop replacements
into `~/Library/Application Support/Coompanion/`:

```
~/Library/Application Support/Coompanion/
  sprites/
    mini.png          # your sprite sheet (6-col, 512×512 cells)
    manifest.json     # frame → animation mapping
  sounds/
    meow/             # .wav or .mp3 files
    purr/
    chirp/
    startle/
```

The app picks up the overrides at next launch.

---

## Architecture

The app is intentionally split into two layers:

- **`CoompanionCore`** — pure logic, no UI frameworks. The brain: state
  machine, decision tables, personality config. Fully unit-testable. This is
  also the layer where an AI driver will plug in.
- **`Coompanion`** — the body: window, renderer, input, audio, menu bar.

This split is deliberate. Anything that emits the right `Command`s can drive
the cat — a timer, a local LLM, a remote agent, whatever. `LocalController`
is the only class you'd replace to change who's in charge.

For a full walkthrough of every file and how the loop works, see
[ARCHITECTURE.md](ARCHITECTURE.md).

---

## Contributing

This is a personal project but PRs are welcome, especially:

- New idle behaviours / animations
- Agent integration experiments
- Accessibility improvements
- More cat art

---

## License

MIT. See [LICENSE](LICENSE) for details.

---

*Named after Minnie — she has no idea she's famous now.*
