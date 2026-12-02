# Brief: Voice-first lift tracker for iPhone + Apple Watch

(Original product brief from the owner. PLAN.md is the approved design derived from it.)

## Goal
Build a native iOS + watchOS app whose core purpose is progressive overload tracking and guidance. The hardest part of lift tracking is that people forget to log, so the app must make logging nearly effortless: I say the exercise and weight to my Watch before a set, the Watch counts reps from motion, then asks me to confirm when the set ends. The app tells me what weight/reps to do next based on my history.
I have a Mac with Xcode and a paid Apple Developer account (CloudKit/HealthKit available). I'll set the signing team myself.

## How to work
1. Before writing code, read this whole brief and write `PLAN.md` (done, approved).
2. Use XcodeGen (`project.yml`) so the project is text-defined and reproducible. Build and test with `xcodebuild` from the CLI after every milestone; don't move on with a red build or failing tests.
3. Work milestone by milestone. After each: build, run tests, commit, and give a 3–5 line summary + what to test on device.
4. Verify any Apple API you're unsure of against the installed SDK/docs instead of guessing (especially watchOS availability). If an API doesn't exist on watchOS, say so and propose the alternative.
5. Keep explanations brief. Ask only when a decision is hard to reverse.
6. Model usage: if Fable is the default model, use it only for planning, architecture, reviewing and cross-checking; do implementation and testing with Sonnet subagents, with Fable stepping in to guide when they're stuck.

## Platform & stack
- SwiftUI, Swift 6 concurrency, latest SDK in installed Xcode. Minimum iOS 26 / watchOS 26.
- Targets: iOS app, watchOS app, shared Swift package (`LiftCore`) for models, parser, progression engine, rep-detection algorithms (pure Swift, unit-testable, no UI).
- Persistence: SwiftData with CloudKit (private DB) on both devices. CloudKit constraints: all properties optional or defaulted, no `@Attribute(.unique)`, optional relationships.
- Live phone↔Watch state during a workout: WatchConnectivity (PLAN adds HealthKit workout mirroring).
- HealthKit: `HKWorkoutSession` + `HKLiveWorkoutBuilder` on Watch, traditional strength training; save heart rate + active energy; workout appears in Apple Health.
- Charts: Swift Charts.

## Core user flow (Watch)
1. Start workout: by voice ("start push day"), tap, or a notification when I arrive at the gym (iPhone region monitoring → "Start workout?"). Starts the HealthKit session.
2. Before each set I speak: "deadlift 225". Watch shows "Deadlift · 225 lb" and arms the rep counter for that exercise.
   - Only exercise name ("deadlift") → fill this week's suggested weight.
   - A machine description ("the one where I sit and pull handles down to my chest") → show top guess with a photo to confirm; "next"/swipe for the next guess. Once confirmed, remember my phrase as an alias.
3. During the set: Watch counts reps from motion. No input needed.
4. Set end: detected automatically (reps stop + stillness). Haptic tap + "Deadlift 225 × 5 ✓". Auto-commits after a few seconds; I can say/tap a corrected number, "undo", or "same again".
5. Rest timer auto-starts; at the end: haptic + "Set 2: deadlift 225".
6. Finish workout by voice or tap → summary, saved to Health. Summary flags unlogged sets detected by motion ("3 unlogged sets around 6:40 PM — what were they?").

## Voice input
- All actions voice-capable; touch is the fallback.
- No continuous listening/wake word for third-party apps, so the mic opens via: on-screen mic button; double-tap (`handGestureShortcut(.primaryAction)`, Series 9+/Ultra 2+); Action button on Ultra if feasible; Siri via App Intents ("log bench 185 for 8").
- Speech-to-text: verify what's available on watchOS (`SFSpeechRecognizer` believed unavailable). Often spoken quietly; design for short utterances.
- Command parser in `LiftCore` (deterministic, no network): exercise name/alias matching (fuzzy: "bench", "RDL", "lat pull down"), weight (lb default, kg supported), reps ("for 8", "x8", "8 reps"), commands ("same again", "add 5", "drop 10", "undo", "next", "yes", "rest 2 minutes", "start <routine>", "finish", "what weight today"). Heavy unit tests with messy dictation (e.g. "bench one eighty five for eight").
- If the parser can't resolve an exercise, fall to the machine guesser.

## Machine guesser
- Protocol `ExerciseGuesser`, two implementations; ship on-device first:
  1. On-device: Apple Foundation Models on iPhone (Watch sends text over WatchConnectivity, gets top-3 exercise IDs back), constrained to library IDs via guided generation.
  2. Cloud fallback: Claude API, same contract. API key in Keychain, entered in phone settings. Send only the description text, never health data.
- Exercise library: bundle an open-licensed dataset with images (e.g. free-exercise-db; verify license). Watch-sized thumbnails. Each exercise: id, name, aliases, equipment, primary muscles, upper/lower body, rep-detection profile.

## Rep counting (motion)
- During the HealthKit session, `CMBatchedSensorManager` where supported, else `CMMotionManager` device motion (~100 Hz). Verify availability per model.
- Algorithm in `LiftCore`, pure functions over sample arrays: project user acceleration onto gravity (vertical) + configurable secondary axis per exercise; low-pass; peak/valley detection with hysteresis; min/max rep duration; adaptive thresholds learned from previous sets of that exercise.
- Armed mode: use the announced exercise's profile, raise sensitivity (calf raises must work).
- Set-end: no rep for N seconds + low variance.
- Must work for barbell lifts incl. deadlift/squat, calf raises, dumbbells, cables, pull-ups. Fixed-handle machines may fail: still try, fall back to asking reps by voice when confidence is low.
- Output per set: rep count, confidence, per-rep timestamps, concentric/eccentric durations (best effort).
- Record raw sensor data for every set (compressed, per-set file, synced or exportable from phone). Replay harness + unit tests on recorded/synthetic signals.

## Progression engine (the core)
- Per exercise: target rep range (e.g. bench 6–10), increment (default +5 lb upper, +10 lb lower), all user-editable.
- Default rule (double progression):
  - Hit top of range on all working sets last session → increase weight.
  - Within range → same weight, aim for more reps.
  - Below range, or rep speed dropped sharply → hold or reduce slightly.
  - Stalled 2+ weeks → suggest a fix (deload ~10% and rebuild, or change rep range).
- Estimated 1RM (Epley) and volume per lift.
- Pure, fully unit-tested with table-driven cases; structured so tempo/velocity-loss signals can feed in later.

## iPhone app
- Today: planned workout + suggestions per exercise.
- History: sessions → exercises → sets (weight, reps, tempo, confidence); edit/fix/add forgotten sets.
- Progress: per-lift charts (e1RM, top set, volume), weekly "direction": progressing / stalled / suggested change.
- Exercises: library browser with photos, rep ranges, increments, my aliases.
- Routines (e.g. Push/Pull/Legs) for "start push day".
- Settings: units, rest defaults, gym location for auto-start, guesser mode (on-device/cloud), Claude API key, export raw sensor data + CSV.

## Milestones
- M0 Project skeleton (XcodeGen, 3 targets, CI-style build script, empty tests passing).
- M1 Data model + SwiftData/CloudKit sync + iPhone history/exercise screens with manual entry.
- M2 Watch workout session + HealthKit save + manual set logging on Watch + rest timer + live sync.
- M3 Voice input + command parser + App Intents/Siri + double-tap mic.
- M4 Rep counting v1 + set-end detection + confirm/auto-commit flow + raw sensor recording + replay harness.
- M5 Progression engine + suggestions on Watch and phone + progress charts/weekly direction.
- M6 Exercise library with photos + machine guesser (on-device, then Claude fallback) + alias learning.
- M7 Anti-forgetting: gym arrival prompt, unlogged-set detection, end-of-workout review.
- Phase 2 (later, not now): tempo-based coaching cues on Watch.

## Quality bar
- `LiftCore` has strong unit test coverage (parser, progression, rep detection on fixtures).
- No force unwraps in app code; handle missing permissions (HealthKit, motion, mic, location) gracefully with clear prompts.
- Battery: high-rate sensors only while a set is armed/active.
- Privacy: health and workout data stay on device + iCloud; nothing leaves except guesser text when cloud mode is on.
