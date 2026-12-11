# Change: Home training and daily walks (PLAN-016)

- **Date:** 2026-12-11
- **Commit / PR:** branch `plan-016-home-training-and-walks`, from `a046e15` (on top of `plan-018-experience-pass`). Not merged into `main`; no PR, by your choice.
- **Status:** Implemented; device check pending (you)
- **Related task:** PLAN-016 (Roadmap 2, phase E, plus walks)
- **Related ADRs:** ADR-001 (schema V7 amendment). No new ADR.

## Why

You train at home for now, with no equipment, and want to walk 7,000–10,000 steps a day. Anchor should plan and nudge both, and one switch brings the gym back when you join one.

## What changed

- **Schema V7** (additive, lightweight): `Exercise.placeRaw`, `UserProfile.trainingPlaceRaw` (both default gym), walk settings on `NotificationPreferences` (on, 8,000 steps, 13:30 and 18:30, step counting off), and a new `WalkDay` (start of day, done/skipped, optional step count). V6 frozen; V6 fixture generated before the change.
- **Where I train: Home / Gym** in Settings. Home shows a no-equipment program on the same split days (`HomeProgram`), seeded once and only if no home exercise exists; gym exercises and history are never touched. "Gym day" reminders are now "Workout reminders" and say "Home workout · <split>" at home.
- **Home logging**: reps only (weight saved as 0, never prefilled), timed holds in seconds, a "try <harder variation> next time" hint with a Switch button once every set hits the top of the range. Home names never equal gym names, so histories stay separate. Progress and History show reps or seconds for home sets, never "0 kg".
- **Walk nudges**: two a day, in free time only (moved to a block's end, dropped past 90 minutes, in quiet hours or wind-down), with Done, Later (30 min, once) and Skip today. A movement break within 30 minutes of a walk is dropped. Paused in Away. Today has a walk row with Undo; Progress shows walks this week; Settings has a Walks section.
- **Step count** (opt-in): today's steps from the iPhone's motion chip (CoreMotion, Motion & Fitness permission). Asked only after you tap Allow on Anchor's explainer. With steps, the walk row shows progress, nudges stop once you reach the target, and the evening nudge says how far you are ("About 2,800 steps to go"). Only today's total is stored, on `WalkDay`.
- **Docs**: `DATA_FLOWS.md` (flow 18), `MODULES.md`, `PERSISTENCE.md`, ADR-001 amendment, `PLAN-016-impact.md`, the gallery in `PLAN-016-gallery/`.

## Impact

- Views: Settings (Where I train, Workout reminders, Walks, Count my steps), Today (home workout, walk row), Workout screen, Progress, History, the debug gallery.
- Models / persistence: schema V7 as above. No existing data rewritten.
- Services / calculations: `NotificationPlanner`, `NotificationScheduler`, `NotificationActionRouter`, `UndoCoordinator`, `WalkRepository`, `StepCounter`, `WorkoutProgression`, `HistoryInsightQuery`, `SeedData`, `SuggestionCoordinator`.
- Platform permissions / background behaviour: new Motion & Fitness permission (`NSMotionUsageDescription`), only when you turn step counting on. No entitlement change. Up to two walk nudges a day (fewer movement breaks near them). Nothing leaves the device.

## Decisions

Approved 2026-12-11: "Approve as recommended" (P16-A to P16-E); gallery approved: "Yes, build it". Rulings made during the work, all in the plan's progress log:
- Today at home shows both the exercise list and the next-set logger.
- Switch renames the movement on every day; older sets stay under the old name.
- Walks pause in Away mode; the Today walk row stays.
- A skipped walk stays skipped even if steps later reach the target.
- Done / Skip today stay on the steps row (the gallery didn't show them).
- No step average on Progress.
- No V7 → V6 rollback test (same accepted gap as V6).

## Validation

- **Full suite at `217022f`** (`xcodebuild test`, scheme `Anchor`, iPhone 17 simulator, iOS 26.5): 571 unit tests (1 skipped, the fixture generator; 0 failures) and 24 UI tests (0 failures), `** TEST SUCCEEDED **`.
- **After the final fix wave (`b2efe39`)**: 575 unit tests green and the walk-row and switch-to-home UI tests green on iPhone 17 Pro; the full UI suite was not re-run after it.
- `testWakeCheckDelayAppearsOnlyWhileAskIfImUpIsOn` fails on the iPhone 17 Pro simulator only (also before this work); it passes on iPhone 17.
- **Not checked on a device:** the real pedometer and the Motion & Fitness prompt (the simulator has none), steps compared with the Health app, a real day of walk nudges, Gym ↔ Home on your phone.

## Follow-up

- "Gym schedule", the History "Gym" filter, Insights "Morning gym" and the seeded "Gym session" checklist item still say gym.
- The hint's variation names "Leaning doorway towel row" and "Straight-leg chair dip" were written by the implementer.
