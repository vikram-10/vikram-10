# Remaining work

As of 2026-12-28. Every feature in `BRIEF.md` that can be built without the
owner's Watch, data or decision is written, and passes `./scripts/ci.sh`.
**Nothing below has run on a real iPhone or Watch.** The simulator has no
motion, heart rate or Watch microphone.

## Needs a real Watch

Try in this order; each one leans on the one before.

1. **Counting.** Bench, row, curl, a machine, a paused deadlift. Note the count
   the Watch gave against the real one.
2. **Talking.** "bench 185", "same again", "no, 8", "undo", "start push day",
   with the phone nearby and again with it out of reach (dictation opens).
3. **Time under tension.** Two taps on the wrist at the target. Is the ring in
   step with the set?
4. **Between sets.** Does the set end by itself after racking? Do walking or
   chatting ever show up as "Did I miss one?" on the summary?
5. **Siri and the Action button.** "Log a set in Spotter". The Action button
   exists on Ultra only.
6. **Heart rate, Health and arrival at the gym.** HealthKit entitlements were
   added, so the first signed build may need the capability switched on.

## Needs recorded sets

- **Rep-detection tuning.** It is exact on sets simulated from real distances
  and speeds, including pauses and level lifts. Real wrists are messier. Each
  counted set is recorded; export them in Settings and run
  `swift run --package-path Packages/LiftCore liftreplay <files>` to compare
  the count with what was confirmed.
- Lifts where the wrist hardly moves (leg press, leg extension, leg curl)
  cannot be counted from the wrist. Say the reps.

## Needs a decision

- **Watch model** (Ultra or Series 9+). Decides whether the Action button can be
  tested, and whether the 200 Hz recording runs. Everything falls back.
- **Bedrock.** It is blocked at the AWS account level and the Anthropic provider
  works with a key. Deleting `Services/Bedrock` removes about 600 lines.

## Not done

- **Exercise photos.** Needs a download from free-exercise-db, and a check of
  where the images came from first.
- **TestFlight.** Build 3 predates all of this.
