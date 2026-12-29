# Spotter (internal target name: Overload) — project instructions

Read `BRIEF.md` (requirements) and `PLAN.md` (approved design) before working.

## Status
- Feature-complete against BRIEF.md in code as of 2026-12-28, but not yet run on a real device. `REMAINING.md` has the device test list and what is left. TestFlight still has build 3 from 2026-12-02, which predates most of it.
- `./scripts/ci.sh` runs LiftCore, both app builds, then the app and UI tests on two simulators (about 3 minutes). `./scripts/verify_apis.sh` has been run; findings are in PLAN.md §6.
- Callbacks handed to CoreMotion, WatchConnectivity, HealthKit or Speech from a `@MainActor` type need `@Sendable`, or they trap on a real device.
- The Watch app takes `-demo <screen>` in debug builds to open any workout screen with sample data.
- App name: **Spotter** everywhere (bundle `$(BUNDLE_PREFIX).spotter`, shipped on TestFlight). Earlier work drifted to "Milo" in user-facing strings; normalized back. `GymMonitor.regionID` stays `"milo.gym"` on purpose — changing it would orphan the monitored region on existing installs.

## Decisions already made (don't re-ask)
- Speech: Watch records a short clip → iPhone transcribes with exercise-vocabulary hints → text back; system dictation sheet as fallback when phone unreachable. Revisit only if verify_apis.sh shows on-Watch speech APIs.
- Live sync: HealthKit workout mirroring for live workout state + WatchConnectivity for everything else.
- Single writer: Watch writes workout data during a workout; phone mirrors in memory.
- App code stays in this repo for now.

## Rules
- After every milestone: `./scripts/ci.sh` green → commit → push → 3–5 line summary + what to test on device. Never move on with a red build.
- `LiftCore` stays pure Swift (no SwiftData/CoreMotion/Accelerate) so it also tests on Linux.
- Signing: `Config/Signing.local.xcconfig` (gitignored) holds DEVELOPMENT_TEAM and BUNDLE_PREFIX; ask the owner if missing.
- No force unwraps in app code. Keep explanations brief; ask only for hard-to-reverse decisions.
- Watch model: unknown — ask the owner (Ultra vs Series 9+) before M3.
