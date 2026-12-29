# Remaining work

Audit of the code on this branch against `BRIEF.md`, as of 2026-12-29.
M0–M7 are committed and TestFlight build 3 is up; these are the gaps that
remain. Each item says what it needs, because most of them cannot be finished
in a Linux cloud session — there is no Xcode, so app-target code cannot be
compiled and the brief's rule is to never move on with a red build.

## Top priority (asked for 2026-12-28)

A. **UI and UX pass.** Every Watch and iPhone screen, looked at running. Watch:
   text readable mid-set, one obvious mic button, next weight front and center.
   Remaining features are held to the same bar.

B. **Live time under tension.** During a set the Watch shows a running timer
   against a target and taps the wrist when the target is reached, so the lifter
   knows when to release without looking. Sensible default target, editable per
   exercise. No single number is proven optimal, so say so in the UI. Timing
   needs checking on a real Watch.

## Needs a Mac (Xcode)

1. **App Intents / Siri — not implemented.** No type in the repo conforms to
   `AppIntent`. BRIEF.md M3 asks for "log bench 185 for 8" via Siri and an
   `StartWorkoutIntent` for the Ultra Action button; PLAN.md §4 settles the
   phrasing constraint (App Shortcut phrases cannot carry free text, so the
   flow is "Log a set in Spotter" → Siri asks → free text → `SetCommandParser`).
   The parser it would feed is done and tested; only the intents and the
   `AppShortcutsProvider` are missing.

2. **Machine guesser, device half — not implemented.** `ExerciseGuesser`,
   `GuessPrompt` and the offline `LexicalGuesser` now exist in
   `LiftCore/Guessing` with tests. Still to write, in the iOS target:
   a FoundationModels implementation (`SystemLanguageModel.default.availability`
   gate, `@Generable` output constrained to candidate IDs) and an Anthropic one
   over the existing `AIProvider`; then the Watch round-trip
   (`sendMessage` → phone guesses → top-3 back) and saving the confirmed phrase
   as an `ExerciseAlias`. `FoundationModels` appears nowhere in the repo yet, so
   its API surface needs checking against the installed SDK first.

3. **Routines — model only.** `LiftData/Models/Routine.swift` exists and is
   unused. No Routines screen on the phone, and "start push day" does not
   resolve a routine. BRIEF.md lists Routines under the iPhone app and as the
   trigger for voice workout start.

4. **Raw sensor recording — not implemented.** BRIEF.md requires a compressed
   per-set raw file, synced or exportable. `SetRecord.rawDataFile` is defined
   and always nil; nothing writes a file and `transferFile` appears nowhere.
   The `liftreplay` CLI exists but has only synthetic fixtures to replay.

5. **`CMBatchedSensorManager` — not implemented.** `MotionService` uses
   `CMMotionManager` only, at 50 Hz armed / 10 Hz idle. PLAN.md §4 specifies
   batched device motion at 200 Hz during armed sets on S8+/Ultra, falling back
   to `CMMotionManager` at 100 Hz. Needs SDK verification and a device.

6. **Phone-side transcription — not implemented.** The approved decision
   (PLAN.md Q2a) is: Watch records a short clip → iPhone transcribes with
   exercise-name vocabulary → text back, with the system dictation sheet only as
   the fallback. Only the fallback is built (`VoiceSetEntryView` uses a focused
   `TextField`). This is the brief's biggest UX risk and the thing that makes
   logging feel effortless, so it matters more than its line count suggests.

7. **`scripts/verify_apis.sh` has never been run.** It greps the installed
   watchOS/iOS SDKs for the APIs items 2, 5 and 6 depend on. Run it before
   writing any of them, and update PLAN.md §6 risks with what it finds.

8. **CSV export UI.** `LiftCore/Export/CSVExport.swift` now produces the file and
   is tested; Settings has no export section and nothing presents a share sheet.

9. **Wire `VoiceCommand` into the Watch.** `LiftCore/Parsing/VoiceCommandParser`
   now covers the whole spoken vocabulary — "same again", "add 5", "drop 10",
   "undo", "next", "yes", "rest two minutes", "start push day", "finish",
   "what weight today", and rep corrections like "no, 8". `WorkoutController`
   handles none of them: today only a set announcement does anything, so every
   other utterance is silently dropped. Each case needs a controller action
   (`.undo` → remove the last set, `.rest` → start the timer, `.startRoutine`
   → resolve against saved routines, and so on). Depends on item 3 for
   routines.

## Needs your data

10. **Rep-detection tuning.** The detector passes on synthetic fixtures only.
   PLAN.md §6 flags fixed-handle machines and very slow lifts as unreliable, and
   real tuning needs recorded sets from your own wrist — which depends on item 4.

## Needs a decision from you

11. **Watch model** (Ultra vs Series 9+). Still unanswered from PLAN.md §7 Q4.
    It decides whether the Action button path (item 1) and batched sensors
    (item 5) are testable at all.

12. **Bedrock vs Anthropic.** Bedrock is blocked at the AWS account level (the
    use-case form was never submitted). The Anthropic provider works once a key
    is entered in Settings. If Bedrock is not coming back, deleting
    `Services/Bedrock` would remove roughly 600 lines and the SigV4 signer.

## Done in this session

- `LiftCore/Guessing`: `ExerciseGuesser` contract, `GuessPrompt` (prompt +
  tolerant reply parsing, candidate-constrained), `LexicalGuesser`, `NoGuesser`.
- `LiftCore/Export/CSVExport`: sets and per-rep CSV, RFC 4180 quoting,
  locale-independent numbers.
- `LiftCore/Parsing/VoiceCommandParser`: the full mid-workout vocabulary as a
  `VoiceCommand` enum, checked ahead of the set parser so "add 5" and
  "rest 90" stop reading as bare weights.
- 53 new tests; `swift test` is 187/187 green on Swift 6.2 for Linux.
- Normalized the app name to Spotter in user-facing strings (it had drifted to
  "Milo" on the Watch home screen, in both Info.plists' permission prompts and
  in two Settings footers, while the bundle ID and display name stayed Spotter).
