# Ollama AI Brain — Design Spec
**Date:** 2026-06-17  
**Status:** Approved for implementation

---

## Goal

Augment Mini's existing probability-based state machine with a local LLM (Ollama) that periodically plans her behavior based on real context: calendar events, reminders, notes, and user idle time. The state machine remains the fallback — Mini never freezes when Ollama is offline or slow.

---

## Architecture

```
┌─────────────────────────────────────────────────────┐
│  CoompanionCore (unchanged)                         │
│  BehaviorBrain · TransitionTable · Command          │
└───────────────────────┬─────────────────────────────┘
                        │ Commands
┌───────────────────────▼─────────────────────────────┐
│  AIController  (replaces LocalController)           │
│                                                     │
│  ┌─────────────┐    ┌──────────────────────────┐   │
│  │ ScriptQueue │◄───│ OllamaPlanner            │   │
│  │ (executes   │    │ · 120s heartbeat         │   │
│  │  timestamped│    │ · urgent interrupt (30s) │   │
│  │  plan)      │    │ · offline fallback       │   │
│  └──────┬──────┘    └──────────┬───────────────┘   │
│         │                      │                   │
│  ┌──────▼──────┐    ┌──────────▼───────────────┐   │
│  │ BehaviorBrain│   │ ContextGatherer          │   │
│  │ (fallback   │    │ · EventKit (Cal/Remind)  │   │
│  │  dice rolls)│    │ · AppleScript (Notes)    │   │
│  └─────────────┘    │ · IOKit (idle time)      │   │
│                     └──────────────────────────┘   │
└───────────────────────┬─────────────────────────────┘
                        │ Commands
┌───────────────────────▼─────────────────────────────┐
│  AppCoordinator body  (unchanged)                   │
│  PetScene · AudioPlayer · BubbleOverlay (new)       │
└─────────────────────────────────────────────────────┘
```

### New files — all in `Sources/Coompanion/AI/`

| File | Responsibility |
|------|---------------|
| `AIController.swift` | Drop-in for `LocalController`. Owns ScriptQueue + fallback BehaviorBrain ticks. Routes InputEvents to brain. |
| `OllamaPlanner.swift` | 120s heartbeat timer + urgent interrupt scheduling. HTTP POST to `localhost:11434/api/chat`. 8s timeout. |
| `ContextGatherer.swift` | Reads Calendar, Reminders (EventKit), Notes (AppleScript), idle time (IOKit). Returns `MiniContext` struct. |
| `ScriptQueue.swift` | Executes timestamped plan steps via `DispatchSourceTimer`. Signals AIController when plan exhausted. |
| `BubbleOverlay.swift` | Non-activating, always-on-top `NSPanel` that floats near Mini. Auto-dismisses after 6s. |

---

## LLM Protocol

### Input (sent to Ollama)

```json
{
  "current_time": "2026-06-17T20:15:00+06:00",
  "user_idle_seconds": 45,
  "next_events": [
    {"title": "Team standup", "starts_in_minutes": 12, "duration_minutes": 30},
    {"title": "Lunch", "starts_in_minutes": 105}
  ],
  "active_reminders": ["Buy groceries", "Reply to Anika"],
  "recent_notes_count": 3,
  "current_mini_state": "idle",
  "trigger": "heartbeat"
}
```

`trigger` is `"heartbeat"` or `"urgent_event"`.

### Output (returned by Ollama)

```json
{
  "plan": [
    {"offset_s": 0,  "action": "walk"},
    {"offset_s": 20, "action": "sit",   "bubble": "Standup in 12 min!", "sound": "meow"},
    {"offset_s": 50, "action": "groom"},
    {"offset_s": 90, "action": "idle"}
  ],
  "reasoning": "Meeting soon — alert behavior then settle"
}
```

- `action` maps directly to `PetState` raw values (`idle`, `walk`, `sit`, `sleep`, `groom`, `meow`).
- `bubble` and `sound` are optional per step.
- `reasoning` is debug-only, never displayed.
- Plan duration must not exceed 130s (10s buffer before next heartbeat).

---

## AIController State Machine

Three modes:

```
executing_plan  ──plan exhausted──►  fallback_dice
     ▲                                    │
     │                                    │
     └────────── new plan received ───────┘
                        ▲
                        │
               OllamaPlanner delivers plan
```

- `InputEvent`s (drag, click, laser) bypass both modes — always routed directly to `BehaviorBrain.handle()` and take priority.
- After an event-driven state resolves (e.g. `startled` → `idle`), the current mode resumes.

---

## ScriptQueue Behavior

```
On new plan:
  → cancel active timer
  → store steps
  → arm DispatchSourceTimer for first step offset

On timer fires:
  → pop step
  → emit Command(s) via onCommands callback
  → arm timer for next step offset
  → if plan exhausted → notify AIController → switch to fallback_dice

On fallback_dice:
  → AIController resumes 2.5s BehaviorBrain.tick() until next heartbeat
```

---

## Urgent Interrupt Logic

```
CalendarWatcher (EKEventStore notification) detects event ≤15 min away
  → check: time since last urgent call > 30s?
    yes → fire OllamaPlanner with trigger="urgent_event"
    no  → skip (next heartbeat will catch it)
```

`CalendarWatcher` uses OS-pushed `EKEventStoreChanged` notification — zero polling.

---

## BubbleOverlay

- `NSPanel` subclass: `NSWindowStyleMask.borderless`, `NSWindowLevel.floating`, non-activating
- Positioned 16pt above Mini's window, horizontally centered on it
- Auto-dismisses after 6s via `DispatchQueue.main.asyncAfter`
- New bubble replaces current one immediately (no queue)
- Click-through — does not steal focus

---

## Data Sources

### Calendar & Reminders (EventKit)
- Framework: built-in `EventKit`
- Read-only, on-demand before each Ollama call (~5ms)
- Fetches: next 3 events within 24h, all incomplete reminders
- Permission: user grants once via system dialog

### Notes (AppleScript)
- No public Swift API — AppleScript via `Process`/`osascript`
- Fetches: titles + first 100 chars of 5 most-recently-modified notes (~200ms async)
- Permission: "Coompanion wants to control Notes.app" — user grants once
- Failure mode: Notes not running → empty notes context, Ollama call proceeds without it

### User Idle Time (IOKit)
- `CGEventSourceSecondsSinceLastEventType` — no permission required
- Used to bias planning: idle >5 min → LLM more likely to plan `sleep`/`groom`

---

## Privacy

- All data stays on-device. Ollama endpoint: `http://localhost:11434` only.
- Calendar/Notes data held in memory only for the duration of each Ollama call.
- No logging of personal data.

---

## Entitlements (delta from current)

```
com.apple.security.personal-information.calendars
com.apple.security.personal-information.reminders
com.apple.security.automation.apple-events      (Notes AppleScript)
com.apple.security.network.client               (localhost Ollama HTTP)
```

---

## Fallback Chain

```
OllamaPlanner: timeout (8s) or parse error
  → ScriptQueue receives nil plan
    → AIController switches to fallback_dice
      → BehaviorBrain.tick() every 2.5s (today's behavior, unchanged)
        → user notices nothing
```

---

## What Does Not Change

- `BehaviorBrain`, `TransitionTable`, `PersonalityConfig` — untouched
- `AppCoordinator.apply(_:)` — untouched
- `PetScene`, `PetWindow`, `InputController`, `AudioPlayer` — untouched
- `AppCoordinator` change: one line swaps `LocalController` for `AIController`

---

## Model

Tested target: Gemma 4 12B via Ollama. Metal-accelerated on Apple Silicon.  
First-call latency: ~3–5s (model load). Subsequent calls: ~1–3s.  
Timeout: 8s hard cutoff → fallback_dice if exceeded.
