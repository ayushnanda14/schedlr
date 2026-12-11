# PLAN-016: Home training and daily walks

- **Status:** Implemented on branch `plan-016-home-training-and-walks`, not merged; device check pending (you)
- **Created:** 2026-12-11
- **Approved:** 2026-12-11, by you: "Approve as recommended". P16-A option 1 (Where I train), P16-B option B (walk nudges + step count, Motion & Fitness permission), P16-C schema V7, P16-D defaults (8,000; 13:30 and 18:30), P16-E program gallery before building. Gallery approved 2026-12-11: "Yes, build it".
- **Related:** [Roadmap 2](ROADMAP-2-assistant-and-mom.md) phase E, plus walks (new); PLAN-006 (workout as a fitness goal); PLAN-003 (reminders, actions); ADR-001 (schema V7); PLAN-018 (in progress on its own branch).

## Goal

You train at home for now, with no equipment, and walk 7,000–10,000 steps a day. Anchor should plan and nudge both. When you join a gym, one switch in Settings brings back the gym program and its reminders.

## Acceptance criteria

- Settings has **Where I train: Home / Gym**. It starts on Gym so nothing changes until you switch.
- On Home, workout days keep the same weekly schedule (Upper A, Lower A, Upper B, Lower B, rest). Today, Plan and the workout screen show a no-equipment program. The reminder says "Home workout" rather than "Gym". Logging, sets, history and the fitness goal's weekly count work as for the gym.
- Home progression is reps and harder variations, not weight: when every set reaches the top of the rep range, Anchor suggests the next variation (for example knee push-ups, then push-ups, then decline push-ups).
- Switching back to Gym brings back the gym program and reminders. No sets, sessions or history are lost either way.
- A daily walk target (default 8,000 steps; you can set 7,000–10,000) with two walk nudges: after lunch and early evening. Each nudge goes in free time only, never inside a planned block, quiet hours or wind-down. Actions: *Done*, *Later* (30 min), *Skip today*.
- **If you allow Motion & Fitness** (option B below), Today shows today's step count. The evening nudge is skipped when you're already at the target and otherwise says how far you are ("About 3,000 steps to go — a 30-minute walk does it").
- Everything stays on the phone. Step counts are read from the phone's motion chip and never stored beyond today's total. (Task 5: CoreMotion only; the total goes on that day's `WalkDay.stepCount`, and only on a day you've answered or that reached the target.)

## Current state (evidence)

- **Verified:** `NotificationPreferences.gymEnabled` exists. In Settings → Notifications it is the "Gym day" reminder toggle (`NotificationSettingsView.swift:223`). It only turns gym reminders on or off; the workout schedule ignores it.
- **Verified:** the workout model is `Exercise` (name, split day, sets, rep range) plus `GymScheduleDay` (weekday → split day), `WorkoutSession` and `SetLog`. The split days are `upperA`, `lowerA`, `upperB`, `lowerB` and `rest` (`Models/Enums.swift:33`). `Exercise.isRepBased` already logs reps without weight (`Models/Exercise.swift:39`). Nothing marks an exercise as gym or home.
- **Verified:** "Movement breaks" reminders exist: hourly "Stand up for a minute" on weekdays (`NotificationPlanner.swift:533`). They are not walks and have no target.
- **Verified:** there is no step counting, CoreMotion or HealthKit code, and there are no repeating custom activities.
- **Verified:** the current schema is V6 (`AnchorSchema.swift:243`).
- **Unknown, settled in step 1:** every place that reads `Exercise` or "gym" wording (Today's workout card, briefing, suggestions, the fitness goal, widgets).

## Impact

- **Persistence (schema V7, ADR-001 rules):**
  - `Exercise.placeRaw` (gym / home, default gym).
  - `UserProfile.trainingPlaceRaw` (default gym).
  - Walk settings on `NotificationPreferences`: target, on/off and two times.
  - A small `WalkDay` record (date, done/skipped, step total when known) so streaks and Progress can count walks.
  - All additive with defaults. V6 is frozen; a fixture and a migration test are added.
- **Seed:** a no-equipment program for the four split days. It is inserted once for existing stores, only if no home exercises exist, so your data is never overwritten.
- **Planner and notifications:** a home workout reminder kind (or a home variant of the gym reminder) and a new walk reminder kind with *Done / Later / Skip today*. Uses the existing actions, ledger and follow-up rule.
- **Views:** a Settings row, a home exercise list, the variation hint on the log card, a walk row on Today (with steps under option B), and Progress counting walks.
- **Permission, option B only:** Motion & Fitness (`NSMotionUsageDescription` via `project.yml`). No entitlement change: CoreMotion needs no capability.
- **Not touched:** sleep, goals, interview prep, widgets (the Now widget simply shows the home workout block).

## Options considered

### Walks — Option A: planned walk nudges only
- **Pro:** no permission, and simple.
- **Con:** Anchor can't tell whether you walked, so it nudges even on days you've already done 10k, and *Done* is your word for it.

### Walks — Option B: A plus step count from the phone (recommended)
- CoreMotion's pedometer, read when the app opens and at background refresh.
- The evening nudge is skipped or reworded from real steps, which is the "mom who knows" behaviour without the noise.
- **Cost:** one permission prompt.
- **Limit:** background refresh times are up to iOS, so the evening nudge may judge from steps a few hours old.
- No HealthKit, so no new capability and no Health data.

### Training place — Option 1: dedicated "Where I train" setting (recommended)
- Program and reminders follow it.
- The "Gym day" reminder toggle becomes "Workout reminders" and still mutes them on either program.

### Training place — Option 2: reuse the "Gym day" reminder toggle as the switch
- No new setting.
- **Con:** you could no longer silence workout reminders without also changing program, and a reminder toggle that swaps your exercises is surprising.

## Decisions required

- **P16-A:** "Where I train" setting (option 1), or reuse the "Gym day" toggle (option 2). Recommended: 1.
- **P16-B:** walks with step count (B, Motion & Fitness permission) or nudges only (A). Recommended: B.
- **P16-C:** schema V7 as listed above, under ADR-001.
- **P16-D:** walk defaults: target 8,000; nudges at 13:30 and 18:30, moved into the nearest free slot. Recommended as listed; all editable in Settings.
- **P16-E:** the home program (step 2 lists it), shown as a gallery for your OK before it's built.

## Implementation steps

1. Impact analysis: every reader of `Exercise`, gym wording and `gymEnabled`. Freeze V6; add V7, its fixture and migration tests.
2. Gallery: Settings row, home program, the variation hint, the walk row and reminder text. **Stop for your OK.**
3. Training place: setting, home seed, program switch, reminder wording, variation hint. Tests for the switch keeping history and the seed running once.
4. Walk nudges: preferences, planner kind, free-slot placement, actions, `WalkDay`, Progress count. Tests with `FixedAnchorClock` and `FakeNotificationCenter`.
5. (B) Step count: pedometer client behind a small protocol with a fake for tests; permission request at first walk setup; evening-nudge rule; Today row.
6. Docs (DATA_FLOWS, MODULES), change record, full suite, one review, install on your phone.

## Validation

- Unit tests per rule (seed idempotence, switch round-trip, walk placement around blocks and quiet hours, skip-at-target).
- Migration tests from every fixture to V7.
- Full suite on iPhone 17 (`xcodebuild test … -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'`) and one reviewer pass.
- On your phone: steps match the Health app roughly, nudges land in free time, switching to Gym and back.

## Risks and rollback

- The migration is additive; rollback is a revert before release. Your store is never reset.
- Step counts from the motion chip differ a little from a watch; the nudge uses round numbers.
- Starts after PLAN-018 is closed, to avoid two schema-adjacent branches at once (PLAN-018 has no schema change, so the order is for review load, not safety).

## Outcome

Implemented 2026-12-11 as approved, in six reviewed steps plus one final-review fix wave. Full suite at `217022f`: 571 unit and 24 UI tests green on iPhone 17. Change record: [2026-12-11](../changes/2026-12-11-home-training-and-walks.md). Still open: your device check (steps vs Health, a day of walk nudges, Gym ↔ Home).
