# Change: A proposed day, lighter tracking, late bedtimes, bigger widget (PLAN-019)

- **Date:** 2026-12-12
- **Commit / PR:** branch `plan-019-daily-plan`, from `main` at `930a6a2`. It includes the earlier fix branch `fix-suggestion-edit-hang`. Not merged into `main`, and there's no PR, by your choice.
- **Status:** Implemented; device check pending (you)
- **Related task:** PLAN-019 (your five gaps after a day of use)
- **Related ADRs:** ADR-001 (schema V8 amendment), ADR-002 (unchanged: the widget still reads only the snapshot). No new ADR.

## Why

After a day of real use you reported five gaps:
- Today kept saying "Nothing planned right now".
- A 7:30 AM bedtime after a night up was refused.
- The checklist was full of things you aren't doing.
- Home workouts needed a quick free-text log.
- The widget was too small.

You also found a freeze in the app.

## What changed

- **Freeze fixed.** Edit on "Turn off workout reminders?" pushed Notification settings onto Today's hidden-bar stack, where it re-rendered forever. It now opens as a sheet, after the suggestion sheet has closed.
- **Schema V8**, additive only:
  - `DailyChecklistItem.isActive`, default on.
  - A new `UsualDay` model: work hours, lunch, dinner and routine switches per weekday.
  - V7 is frozen, with a V7 fixture.
- **Late bedtime.**
  - From the usual wake until noon, going to bed counts as last night when last night has no bedtime yet. It's offered by the morning sleep question ("Going to bed now"), the wind-down row and the Going to bed Shortcut.
  - The bedtime picker accepts times up to noon. A leftover bedtime notification tapped the next morning only acknowledges.
  - While you're in bed after a night up, reminders wait. A forgotten sleep ends itself after 10 hours.
- **Large Now widget.** It shows:
  - Now, with a live countdown ("1 hr, 12 min left") and a bar.
  - Next.
  - Up to five more items today.

  Rows advance on their own between updates. Older snapshot files still read.
- **Checklist you control.**
  - Settings → Checklist: turn items on or off, rename them, add your own, delete your own.
  - Turned-off items leave Today and streaks. Their history stays.
  - At home, the gym item reads "Workout" and ticks itself when you log a workout.
- **Home workout log.**
  - Tick last time's exercises, or type "3 sets of 12 squats", "plank 3x45s" or "20 min cardio". Anything unreadable is shown back, never guessed.
  - A name that matches a gym exercise is saved as "<Name> at home", so gym history never mixes with home sets.
  - The "Workout time" notification opens the log.
  - The built-in home program is retired. Past sets keep their history.
- **My usual day and the proposed day.**
  - Settings → My usual day: work hours per weekday (default Mon–Fri 10:00–19:00), lunch 13:30, dinner 20:30, and routine switches.
  - Each morning Today shows "Your day, suggested", built from Work, Lunch, workout, goal sessions in the gaps, Dinner and the wind-down. Accept, Edit or Not today; nothing is added until you accept.
  - Accepted blocks get one reminder each, with no "Still on?" follow-up.
  - "Still working" at the end of Work moves the evening through the existing replan.
  - Before you've set up your usual day, Today offers "Set up my usual day", with "Not now".
- **Docs.** `DATA_FLOWS.md` (flows 2, 9, 15, 17, new flow 19), `MODULES.md`, `PERSISTENCE.md`, `COPY.md`, the ADR-001 amendment, and the gallery in `PLAN-019-gallery/`.

## Impact

- **Views:**
  - Today: the proposed-day card, the late-bedtime row and sheet, Log workout, the time rail.
  - Settings: Checklist, My usual day.
  - The Workout screen at home.
  - The large widget.
- **Models and persistence:** schema V8 as above. No existing data is rewritten or deleted. The 20 PLAN-016 home exercises stay in the store but are unused.
- **Services:**
  - Changed: `StatusRepository`, `NotificationPlanner`, `NotificationScheduler`, `BriefingRepository`, `ExecutionFactsRepository`, `LocalSwiftDataStore`, `ScheduleRepository`, `NowActions`, `WidgetSnapshot` and its writer.
  - New: `DayProposer`, `DayPlanCoordinator`, `WorkoutTextParser`.
- **Notifications:**
  - A full default day with an accepted plan comes to at most 12 notifications; a test checks this.
  - Routine blocks get no follow-ups and don't count as ignored reminders.
- **Permissions and privacy:** no new permission, no entitlement change. Nothing leaves the phone.

## Decisions

- **Approved 2026-12-11:** "Approve as recommended" (P19-A to P19-H). Gallery approved: "Yes, build it".
- **Rulings made during the work** (all in the progress log):
  - Only the in-app button and the Shortcut log a night-up bedtime; a notification tap doesn't.
  - "Going to bed now" lives in the morning sleep question.
  - Lunch, dinner and the workout are movable, so Still working moves them.
  - Routine blocks get no follow-ups.
  - "My usual day" starts with defaults only after you first open it.
  - Wind-down is an info row, not a block.
  - Your untick wins for the day.
  - Undo of a workout log removes its tick and its rows.
  - At home the workout reminder has the single "Log workout" action.

## Validation

- **Unit tests:** 642, green after the final fixes (iPhone 17 Pro simulator, iOS 26.5).
- **UI tests:** the new bedtime, checklist, workout-log and proposed-day tests are green, as is the freeze test.
- **Full suite at `e8014dd`** (iPhone 17, iOS 26.5): 642 unit (1 skipped) and 29 UI tests, 0 failures, `** TEST SUCCEEDED **`.
- **Not checked on a device:**
  - the widget on your home screen
  - a real night up
  - logging from the notification
  - an accepted day's reminders across a real day
  - VoiceOver on the new screens

## Known limits and follow-ups

- The briefing's "Your day is ready" line appears only when the reminder refresh runs that morning. The card on Today always shows.
- The widget and Live Activity don't reflect "Still working".
- With a Fitness goal, the routine workout block carries the goal's title, and a home log doesn't complete it.
- Renaming "Pre-workout snack" to a title without "Pre-workout" makes it the auto-ticking workout item.
- Your own checklist items can't be reordered.
- A gym plan imported from a JSON file is deferred until you join a gym (P19-E).
