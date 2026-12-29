# PLAN — Voice-first lift tracker (iPhone + Apple Watch)

Working name: **Overload** (rename freely; bundle prefix set in `project.yml`).

## 1. Architecture

```
┌──────────────── Apple Watch (source of truth during a workout) ───────────────┐
│ SwiftUI views ─ WorkoutController (@MainActor, @Observable state machine)      │
│   ├─ HealthService      HKWorkoutSession + HKLiveWorkoutBuilder (+ mirroring)  │
│   ├─ MotionService      CMBatchedSensorManager / CMMotionManager → RepDetector │
│   ├─ VoiceService       mic capture → transcript → LiftCore.CommandParser      │
│   ├─ SetRecorder        per-set raw sensor file (LZFSE)                        │
│   └─ Store              SwiftData (CloudKit private DB)                        │
└─────────────┬───────────────────────────────────────────────┬─────────────────┘
   live state │ HK mirrored-session data channel + WatchConnectivity            │ CloudKit
┌─────────────┴───────────────────────────────────────────────┴─────────────────┐
│ iPhone: Today / History / Progress / Exercises / Routines / Settings          │
│   ├─ GuesserService   FoundationModels (on-device) | Claude API (opt-in)      │
│   ├─ SpeechService    transcribes Watch audio (see Q2)                        │
│   ├─ GymMonitor       CLMonitor region → "Start workout?" → startWatchApp     │
│   └─ Store            SwiftData (CloudKit private DB)                         │
└───────────────────────────────────────────────────────────────────────────────┘
```

Rules:
- **Single writer for workout data.** The Watch writes sessions/sets during a workout; the phone only mirrors live state in memory. Phone edits mid-workout are sent to the Watch as commands. After the workout, either device can edit (CloudKit merges). Every record carries `uuid` + `modifiedAt`; a dedupe pass (keep newest per `uuid`) runs on launch as a safety net, since CloudKit forbids unique constraints.
- **Watch never depends on CloudKit freshness for guidance.** The phone pushes a compact snapshot (routines, per-exercise suggestions, aliases, rep-tuning params) via `updateApplicationContext`; the Watch also computes suggestions locally from its own store as fallback.
- **LiftCore is pure Swift**, no Apple-only frameworks (no SwiftData/Accelerate/CoreMotion), so it builds and tests on Linux and macOS alike.

## 2. Module layout

```
project.yml                      XcodeGen: iOS app, watchOS app, app test targets
Packages/LiftCore/Package.swift
  Sources/LiftCore/
    Model/         value types: ExerciseDef, SetRecord, SessionRecord, Units, RepProfile
    Library/       ExerciseLibrary (load bundled JSON), AliasIndex, fuzzy matcher
    Parser/        Tokenizer, NumberWords ("one eighty five"), CommandParser → Command
    Progression/   ProgressionEngine, e1RM (Epley), volume, stall detection, plate rounding
    RepDetection/  Filters (biquad), SignalProjection, PeakDetector, RepDetector,
                   SetEndDetector, BurstDetector (unlogged sets), Confidence, Tuning
    Guessing/      ExerciseGuesser protocol, CandidateRetriever (lexical prefilter)
  Sources/LiftData/    SwiftData @Model types + mappers to LiftCore values
                       (wrapped in #if canImport(SwiftData))
  Sources/liftreplay/  CLI: run RepDetector over a recorded/synthetic file, print reps
  Tests/LiftCoreTests/ Swift Testing, table-driven; Fixtures/ (dictation corpus, signals)
Apps/iOS/        App, Features/{Today,History,Progress,Exercises,Routines,Settings},
                 Services/{Guesser,Speech,GymMonitor,Connectivity,Export}, Intents/
Apps/Watch/      App, Features/{Start,ActiveSet,Confirm,Rest,Summary},
                 Services/{Health,Motion,Voice,Recorder,Connectivity}, Intents/
Shared/          AppIntents shared by both apps, connectivity message schema
Resources/ExerciseLibrary/  exercises.json + thumbs (watch 96px, phone 400px)
scripts/ci.sh    xcodegen → swift test (LiftCore) → xcodebuild build+test (iOS sim, watchOS sim)
scripts/build_library.py   free-exercise-db → exercises.json + thumbnails + rep profiles
```

## 3. Data model

Bundled library is **read-only JSON, not in SwiftData** (≈870 entries; no reason to sync it). SwiftData only holds user data. All properties defaulted/optional, all relationships optional, no unique attributes.

| @Model | Key fields |
|---|---|
| `WorkoutSession` | uuid, startedAt, endedAt?, routineID?, healthKitWorkoutID?, notes, modifiedAt, `sets: [LoggedSet]?` (cascade) |
| `LoggedSet` | uuid, exerciseID (library id or custom uuid), order, weight (Double, as entered), unit (lb/kg), reps, isWarmup, source (voice/tap/motion/siri/backfill), repConfidence?, repTimestamps [Double], concentricAvg?, eccentricAvg?, rawDataFile?, performedAt, modifiedAt, `session?` |
| `ExerciseSettings` | exerciseID, repRangeLow/High, increment, unitOverride?, restSeconds?, repTuning (Codable: learned amplitude/period stats), modifiedAt |
| `CustomExercise` | uuid, name, equipment, muscles, bodyRegion, repProfile (Codable) |
| `ExerciseAlias` | phrase (normalized), exerciseID, createdAt, useCount |
| `Routine` / `RoutineItem` | name, spokenNames [String]; item: exerciseID, order, targetSets, `routine?` |
| `UserPrefs` (singleton by convention) | units, default rest, gym region (lat/lon/radius), guesser mode |

Weights are stored **as entered** (225 lb stays 225, not 102.058 kg); conversions happen in LiftCore. Raw sensor files live on disk (Watch → phone via `transferFile`), **not** in CloudKit, to avoid iCloud bloat; exportable from the phone.

## 4. Key designs

**Voice.** Mic opens via on-screen button; `handGestureShortcut(.primaryAction)` on that button (double-tap, S9+/Ultra 2+); Action button on Ultra via `StartWorkoutIntent` (starts workout; mid-workout behavior to verify); Siri via App Shortcuts. Constraint: App Shortcut phrases can't contain free-text parameters, so Siri flow is "Log a set in Overload" → Siri asks "What set?" → free-text string → parser. Parser output: `Command` enum (`.setAnnounce(exercise, weight?, reps?)`, `.correctReps`, `.sameAgain`, `.adjust(±Δ)`, `.undo`, `.next`, `.confirm`, `.rest(duration)`, `.startRoutine`, `.finish`, `.queryWeight`, `.unresolved(text)`). Number normalization covers "one eighty five", "two twenty five", "four oh five", "a hundred", and for/four, to/two, ate/eight ambiguity using position + plausibility (weight 5–1000, reps 1–50). Exercise matching: alias table → abbreviation table (RDL, OHP, DB, BB) → token-set/Jaro-Winkler fuzzy match; below threshold → machine guesser.

**Machine guesser.** `protocol ExerciseGuesser { func guess(_ text: String, candidates: [ExerciseDef]) async throws -> [ExerciseID] }`. A lexical retriever in LiftCore narrows ~870 exercises to ~30 candidates (equipment/muscle/motion keywords), then:
1. On-device: FoundationModels on iPhone, `@Generable` output with `@Guide(.anyOf(candidateIDs))`, top-3. Requires Apple-Intelligence iPhone (15 Pro+); `SystemLanguageModel.default.availability` checked, else falls through.
2. Cloud (opt-in): Claude API, small/fast model, structured output constrained to the same candidate IDs; key in Keychain; payload = description text + candidate names only.
Watch sends text via `sendMessage`, shows top guess + thumbnail, "next"/swipe cycles, confirm saves `ExerciseAlias`.

**Rep detection (LiftCore, pure functions over `[MotionSample]`).**
1. Project user acceleration onto unit gravity (vertical) + per-profile secondary axis (e.g. rotation-rate for curls); weighted combination.
2. Band-pass 0.15–3 Hz (biquads), detrend.
3. Peak/valley detection with hysteresis; threshold = max(profile floor, k·rolling σ); armed mode lowers k and floor (calf raises).
4. Rep validity: min/max duration per profile (e.g. 0.5–8 s), amplitude within 0.4–2.5× median of the set.
5. Set end: no rep for N s (profile, default 3.5 s) **and** rolling variance < threshold for 1.5 s.
6. Confidence: period CV, amplitude CV, count of rejected candidates; < 0.6 → ask reps by voice/tap.
7. Adaptive tuning: after each confirmed set, update per-exercise amplitude/period priors (EWMA) stored in `ExerciseSettings.repTuning`.
8. Output: count, confidence, rep timestamps, concentric/eccentric durations (zero-crossings of the filtered vertical signal, best effort).

Sensors: armed/active set → `CMBatchedSensorManager` device motion (200 Hz, S8+/Ultra, requires active workout session; batches arrive ~1 s late — acceptable, set-end latency adds ~1 s) else `CMMotionManager` device motion 100 Hz. Between sets → `CMMotionManager` at 25 Hz feeding a cheap `BurstDetector` (periodic motion ≥3 cycles + HR rise) to flag unlogged sets. High-rate stops on set commit.

**Progression engine.** `suggest(exercise config, history: [SessionSummary], now) -> Suggestion { weight, targetReps, action: .increase/.hold/.reduce/.deload/.changeRange, reason }`. Working sets = non-warmup sets ≥ 90 % of the session's top weight. Rules exactly as in the brief; "reduce slightly" = −1 increment after two consecutive below-range sessions (one below → hold); stall = no top-set e1RM gain across ≥3 sessions spanning ≥14 days → deload 10 % (rounded to plates) or switch rep range. Optional `RepSpeedSignal` input (velocity-loss proxy from concentric durations) already in the signature for Phase 2. Plate rounding: 5 lb / 2.5 kg default, configurable.

**HealthKit.** `.traditionalStrengthTraining`, indoor; HR + active energy via builder; each set added as an `HKWorkoutEvent(.segment)` so sets show in Health; workout metadata includes session uuid. Session mirrored to iPhone (`startMirroringToCompanionDevice`) — gives a reliable live channel and keeps the phone app alive (see Q3).

**Gym auto-start.** iPhone `CLMonitor` circular condition → local notification "Start workout?" (mirrors to Watch) → action calls `HKHealthStore.startWatchApp(toHandle:)` which launches the Watch app into the workout.

## 5. Milestones (each ends with `scripts/ci.sh` green, commit, short summary + device test list)

| M | Deliverable | Tests |
|---|---|---|
| M0 | XcodeGen project, 3 targets + LiftCore package, `ci.sh`, empty tests; **API verification script** greps watchOS 26 SDK swiftinterfaces for Speech/SpeechAnalyzer, FoundationModels, CMBatchedSensorManager, handGestureShortcut, StartWorkoutIntent | trivial |
| M1 | SwiftData models + CloudKit container, dedupe pass, iPhone History + Exercises (minimal seed list) + manual entry/edit | model mappers, dedupe |
| M2 | Watch workout session + HealthKit save, manual set logging (Digital Crown weight/reps), rest timer, live mirror to phone, permission handling | WorkoutController state machine (mocked services) |
| M3 | Voice capture, CommandParser, App Intents/Siri, double-tap mic | parser corpus ≥150 messy utterances |
| M4 | Rep detector v1, set-end, confirm/auto-commit (4 s), raw recording, `liftreplay` + phone debug plot | synthetic fixtures (sine+noise+pauses per lift), later recorded fixtures |
| M5 | Progression engine, suggestions on Watch + phone Today, Progress charts, weekly direction | table-driven engine cases |
| M6 | free-exercise-db library + thumbnails + rep profiles, Foundation Models guesser, Claude fallback, alias learning | retriever + guesser contract tests (fake model) |
| M7 | Gym arrival prompt, BurstDetector unlogged sets, end-of-workout review | burst detector fixtures |

## 6. Risks

Checked against the installed SDKs (Xcode 26.6, iOS/watchOS 26.5) with `scripts/verify_apis.sh` on 2026-12-28.

- **Watch speech** (biggest UX risk). Confirmed: neither `SFSpeechRecognizer` nor `SpeechAnalyzer` is on watchOS. The Watch records, the phone transcribes on device with the lifter's exercise names as hints, and the system dictation sheet is the fallback.
- **Not on watchOS either:** `FoundationModels` (the guesser asks the phone) and `Compression` (use `NSData.compressed`).
- **Present as assumed:** `CMBatchedSensorManager`, `handGestureShortcut`, workout mirroring and `startWatchApp`, `CLMonitor`.
- **Batched motion arrives about once a second**, too late for a live count. It records sets; `CMMotionManager` at 100 Hz does the counting.
- **`StartWorkoutIntent` must open the app**, so the iPhone uses a plain `AppIntent` that launches the Watch.
- **Framework callbacks trap** if written inside a `@MainActor` type without `@Sendable`: Swift 6 checks the thread at run time, and the simulator never delivers the sample that would show it.
- **Rep counting** works on speed along the lift, vertical or level. It cannot see lifts where the wrist stays still, such as leg press; those are spoken. Real tuning needs recorded sets.
- **CloudKit on Watch** syncs opportunistically; mitigated by single-writer + app-context snapshot + dedupe.
- **Foundation Models** only on Apple-Intelligence iPhones with AI enabled; cloud fallback covers the rest.
- **free-exercise-db**: dataset is Unlicense (public domain) to my knowledge; image provenance verified before bundling in M6.
- **Battery**: 100–200 Hz only during armed sets; 10 Hz between sets; all stopped at workout end.
- **Simulator** has no motion/HR; M2/M4 need on-device testing by you.

## 7. Open questions (decisions that are hard to reverse)

1. **Repo/build host.** This repo is your GitHub profile repo, and this cloud session runs on Linux (no Xcode). Proposal: create a new private repo `overload` for the app; I build/test `LiftCore` here (Linux Swift) and run `xcodebuild` on your Mac via Remote Control (or you run `scripts/ci.sh` and paste failures).
2. **Speech path.** (a) *Recommended:* Watch records a short clip (VAD-trimmed, ≤5 s) → iPhone transcribes with Speech framework using exercise-name custom vocabulary → text back to Watch (~1–2 s); falls back to system dictation sheet when the phone is unreachable. (b) System dictation sheet only (works without phone, extra tap, no custom vocab).
3. **Live sync.** *Recommended:* HealthKit workout mirroring for live workout state + WatchConnectivity for guesser/transcription/files/context. (Brief says WC only; mirroring is more reliable and keeps the phone app alive in background.)
4. **Your Watch model** (Ultra? Series 9+?) — decides which of Action button / double-tap / batched sensors I prioritize testing.
