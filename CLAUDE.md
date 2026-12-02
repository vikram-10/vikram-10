# Overload — project instructions

Read `BRIEF.md` (requirements) and `PLAN.md` (approved design) before working.

## Status
- PLAN.md approved. M0 skeleton committed; LiftCore tested on Linux only — confirm `./scripts/ci.sh` is green on the Mac, run `./scripts/verify_apis.sh`, update PLAN.md risks if an API differs.
- Next: M1.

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
