# Spotter (internal target name: Overload) — project instructions

Read `BRIEF.md` (requirements) and `PLAN.md` (approved design) before working.

## Status
- M0–M7 committed; TestFlight build 3 uploaded 2026-12-02. `REMAINING.md` lists what is still missing against BRIEF.md and who/what each item needs.
- `LiftCore` is green on Linux: 187 tests, `swift test --package-path Packages/LiftCore`, Swift 6.2 toolchain. The app targets have not been built since build 3 — `./scripts/ci.sh` and `./scripts/verify_apis.sh` still need a Mac run, and `verify_apis.sh` has never been run at all.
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
