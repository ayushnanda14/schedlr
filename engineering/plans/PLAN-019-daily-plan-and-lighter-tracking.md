# PLAN-019: A proposed day, lighter tracking, late bedtimes, bigger widget

- **Status:** Implemented on branch `plan-019-daily-plan`, not merged; device check pending (you)
- **Created:** 2026-12-11
- **Approved:** 2026-12-11, "Approve as recommended" (P19-A to P19-H). Gallery approved 2026-12-11: "Yes, build it".
- **Related:** Roadmap 2 (phase C "bending timetable" overlaps step 7), PLAN-016 (home training), PLAN-018 (widgets), PLAN-012 (sleep question), ADR-001 (schema V8), ADR-002 (widget reads only the snapshot)

## Goal

After a day of real use you found five gaps. One is a bug, already fixed on branch `fix-suggestion-edit-hang`, not merged. This plan covers the other four:

1. A bigger home-screen widget showing the current activity, its time left, and the rest of today.
2. Going to bed after a night up (7:30 AM) has to work.
3. The checklist and workout logging should fit what you actually do now: no skincare or gym items you aren't doing, and a quick home-workout log in free text. A custom gym plan from a JSON file comes later.
4. Instead of "Nothing planned right now", Anchor proposes a full day each morning from your work hours, goals and routines. You accept or edit it, and each block reminds you.

Your answers (2026-12-11):
- Anchor proposes daily.
- Work is "mostly fixed, often late".
- A late bedtime counts as last night.
- Home workouts use free text plus a remembered list.

## Acceptance criteria

- [ ] **Widget:** a large Now widget shows the current block with a live countdown, Next, and the rest of today (up to 5 rows). When nothing is planned it says so plainly. Small and medium are unchanged.
- [ ] **Late bedtime:** "Going to bed", or the bedtime question, at any time from wind-down until noon logs last night's bedtime, past the usual wake too, when that night has none yet. Reminders due while you're in bed wait until you say you're up. A bedtime after noon is still refused, with a reason.
- [ ] **Checklist:** Settings → Checklist turns any item on or off, renames it, and adds or deletes your own items. Turned-off items disappear from Today and streaks. Nothing is deleted from history.
- [ ] **Workout checklist:** at home, the gym item reads "Workout" and ticks itself once a workout is logged today.
- [ ] **Home log:** at workout time a notification, "Log today's workout", opens a form. It lists exercises you've logged before as toggles, each with your last sets and reps, plus a text box that understands "3 sets of 12 squats", "3 sets of squats of 12 reps", "squats 3x12" and "plank 3x45s". What it can't read is shown back before saving, never guessed. Logs land in the existing workout history and progress. The built-in home program and its progression hints are retired.
- [ ] **Usual day:** Settings → "My usual day" sets work hours per weekday (default Mon–Fri 10:00–19:00), lunch and dinner times, and which routines go in the day: workout, goal sessions, wind-down.
- [ ] **Proposed day:**
  - Each morning, at the briefing or the first app open, Anchor proposes today's plan: work, meals, workout, today's goal sessions in the gaps, and wind-down. It never overlaps existing blocks or sleep.
  - Today shows it as one card, with Accept, Edit and Not today.
  - Accepting creates the blocks, with one Undo.
  - Every accepted block gets the existing block reminder.
  - Nothing is planned without your accept.
- [ ] **Running late:** "Still working" at work's planned end moves the rest of the evening through the existing replan proposal. Sleep is protected, as today.
- [ ] Every new flow is checked at the largest text size, in dark mode and with VoiceOver, and has a UI test.

## Current state (evidence)

- **Verified:** "Nothing planned right now" is Today's empty state when no block is current and none is planned (`TodayView+Schedule.swift:26`). Blocks come only from Quick capture, goal week plans, the Today goal offer or accepted proposals. There is no weekly routine model. `TimeBlockProvenance` already has a `routine` case (`ScheduleDomain.swift:62`).
- **Verified:** block reminders already exist for any `TimeBlock` (`NotificationPlanner`, kind `.timeBlock`).
- **Verified:** the bedtime question accepts a bedtime only up to the night's usual wake (`StatusRepository.resolvedBedtime`, marked as a shortcut). At 7:30 AM after the usual wake, "Going to bed" logs tonight instead of last night: `usualNightDay` moves to today once the usual wake passes.
- **Verified:** the checklist is ten seeded `DailyChecklistItem`s with modes only. There is no on/off and no editor (`SeedData.seedDailyChecklist`).
- **Verified:** a home workout uses the `HomeProgram` ladder. `SetLog` stores `exerciseName`, `weightKg` (0 at home), reps and set number, so free-text exercises fit without a new model.
- **Verified:** the widget snapshot carries `current`, `next`, `status` and `goals` (`Shared/WidgetSnapshot.swift`), with no list of later items. The Now widget supports small, medium and two lock-screen families.
- **Unknown:** how the existing status → occupancy → proposal flow (flow 11) treats a morning spent in bed. Step 3 checks this before changing anything.

## Impact

- **Direct:**
  - `StatusRepository` (bedtime rules)
  - `WidgetSnapshot`, `WidgetSnapshotWriter`, `AnchorWidgets`
  - `DailyChecklistItem`, `SeedData`, a new `ChecklistSettingsView`
  - `HomeProgram` (retired), `WorkoutView` and Today's workout section, a new `WorkoutLogSheet`, a new `WorkoutTextParser` (Domain)
  - `NotificationPlanner` (the workout-log nudge at home)
  - a new `UsualDay` model and `DayProposer` (Domain), a new `UsualDaySettingsView`, a Today proposal card
  - `MorningBriefing` (one line: "Your day is ready")
- **Indirect:**
  - streaks and Progress (turned-off items drop out)
  - History (free-text sets)
  - Insights (home weight-0 handling from PLAN-016 stays)
  - replan proposals (more blocks to move)
  - notification count
- **Persistence (schema V8, additive under ADR-001):**
  - `DailyChecklistItem.isActive` (default true)
  - a new `UsualDay` model: weekday, work start and end, and whether you work that day, plus lunch and dinner times and the routine switches
  - V7 frozen, a V7 fixture, migration tests from every fixture
  - No data rewritten or deleted. Home `Exercise` rows from PLAN-016 stay; they're just no longer used.
- **Dates/time:** the bedtime night boundary moves from "usual wake" to "noon after a logged night up". Proposals are made per day in the local calendar. Work that runs past midnight is out of scope.
- **Notifications/privacy:**
  - Accepted blocks bring their own reminders, so a full day could mean 6–8 more notifications.
  - Movement breaks are already batched. Walks already avoid blocks.
  - A movement break that falls inside a work block stays as it is.
  - No new permission. Nothing leaves the phone. A JSON gym import, later, would read a file you pick in Files and never touch the network.
- **UX states:** first launch with no usual day set (the proposal card offers "Set up my usual day"), Away mode (no proposal), a day you skip with Not today, a proposal made after you've already added blocks.

## Options considered

### Proposed day
- **A, recommended (your choice): propose each morning, you accept.** Keeps decision D-04: nothing moves without a yes. Costs one tap a day.
- **B: a weekly template that fills days automatically.** Less tapping, but blocks appear unasked, and every exception needs undoing. Not chosen.

### Home workout log
- **A, recommended (your choice): free text plus a remembered list, and the program retired.** It matches how you train now. Progression hints go away.
- **B: keep the program and add free text.** Two ways to log the same thing. Not chosen.

### Checklist
- **A, recommended: on/off, rename and add your own, in Settings.** Small, and it keeps history.
- **B: delete the skincare and gym items for you.** Changes your data without asking, and loses their history. Not chosen.

## Decisions required

| Decision | ADR | Status |
|---|---|---|
| P19-A Bedtime from wind-down to noon counts as last night when that night has none; reminders wait while you're in bed | — | Approved 2026-12-11 |
| P19-B Large Now widget; the snapshot gains an optional `later` list (old snapshots still read) | ADR-002 unchanged | Approved 2026-12-11 |
| P19-C Checklist on/off, rename and add, in Settings; the gym item reads "Workout" at home and ticks on a logged workout | — | Approved 2026-12-11 |
| P19-D Home logging by free text plus remembered toggles; the home program is retired; workout-time nudge "Log today's workout" | — | Approved 2026-12-11 |
| P19-E Gym plan from a JSON file you pick: deferred until you join a gym (its own plan) | — | Approved 2026-12-11 |
| P19-F "My usual day" with defaults Mon–Fri 10:00–19:00, lunch 13:30, dinner 20:30 (all editable); a daily proposal you accept; accepted blocks use existing reminders | — | Approved 2026-12-11 |
| P19-G Schema V8: `DailyChecklistItem.isActive`, the new `UsualDay` | ADR-001 amendment | Approved 2026-12-11 |
| P19-H Gallery first (large widget, checklist settings, workout log, usual day, proposal card) for your OK before UI is built | — | Approved 2026-12-11 |

## Implementation steps

These run with `superpowers:subagent-driven-development`: one task at a time, a review after each, commits only, no PR, on branch `plan-019-daily-plan`. That branch starts from `main` with `fix-suggestion-edit-hang` merged in.

1. **Schema V8:** the two additions, V7 frozen, a V7 fixture, migration tests, and the ADR-001 amendment.
2. **Gallery:** the five screens. **Stop for your OK.**
3. **Late bedtime:**
   - Check flow 11 first, for reminders while in bed.
   - Then change `usualNightDay` and `resolvedBedtime` for the case where the night has no bedtime and it's before noon.
   - Tests at 05:00, 07:30, 11:59 and 12:01, on a night with and without a bedtime.
   - UI test: Going to bed at 7:30.
4. **Large widget:** `later` in the snapshot (decoding stays compatible) and the large layout with `Text(timerInterval:)`. Tests for snapshot round-trip and old-file decoding.
5. **Checklist settings:**
   - `isActive`, the editor, Today and streak filters.
   - The gym item reads "Workout" at home and ticks on a logged workout.
   - UI test: turn off AM skincare.
6. **Home workout log:**
   - `WorkoutTextParser`, with table tests for the formats in the acceptance criteria and for unreadable input.
   - `WorkoutLogSheet` with remembered toggles.
   - The workout-time nudge, with a deep link.
   - `HomeProgram` removed from Today and the Workout screen.
   - UI test: log "3 sets of 12 squats".
7. **Usual day and proposed day:**
   - `UsualDay` settings.
   - `DayProposer`, pure Domain, using `GoalPlanner` for goal sessions and `PlannerEngine.freeSlot` for gaps. Tests for overlaps, sleep, Away mode and an already-busy day.
   - The Today card (Accept, Edit, Not today), Undo, and the briefing line.
   - UI test: accept a proposed day, and the blocks and reminders appear.
8. **Close:**
   - Docs: DATA_FLOWS, MODULES, PERSISTENCE, COPY.
   - A full suite on iPhone 17, one whole-branch review, and one fix wave.
   - A change record, then install on your phone for your day-of-use check.

## Validation

- Per task: targeted unit and UI tests on the task's own simulator. Then one full run: `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'`.
- Migration tests from every fixture (V1–V7) to V8.
- Device checks by you:
  - the large widget on the home screen
  - a real late bedtime
  - logging a workout from the notification
  - one accepted day with its reminders

## Risks and rollback

- **More notifications:** an accepted day adds block reminders. Mitigation: proposals are opt-in each day, and the existing 48-request cap and walk/movement rules still apply.
- **Bedtime rule change:** could mis-file a nap as last night. Limited to a night with no bedtime yet, before noon. Undo works as it does now.
- **Retiring the home program:** PLAN-016's ladder and hint go away, while its logged sets stay in history under their names.
- **Schema V8:** additive only. Rolling back means reverting the branch before install; there's no V8 → V7 downgrade (the same accepted gap as earlier versions).

## Outcome

Implemented 2026-12-11/12 as approved: eight reviewed steps plus one final-review fix wave. Full suite at `e8014dd` (iPhone 17, iOS 26.5): 642 unit tests (1 skipped) and 29 UI tests, 0 failures, `** TEST SUCCEEDED **`. Change record: [2026-12-12](../changes/2026-12-12-daily-plan-and-lighter-tracking.md). Still open: your device check (large widget, a night up, logging from the notification, an accepted day).
