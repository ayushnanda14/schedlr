# Data Flows

**Status:** Verified baseline. Last verified 2026-12-06 at commit `8da4ee3`. Startup and checklist steps touched up for PLAN-004. Flows 9 and 15 re-verified against source on 2026-12-11 at commit `2e40388` (PLAN-012, branch `plan-012-follow-ups`, not merged); the other flows were not re-checked then.
Labels: V = Verified · D = Documented · P = Proposed · U = Unknown.

Each flow below lists the trigger, who owns the state, the operation, what is read and written, any derived values, edge cases, and tests.

## 1. App launch → seed → onboarding gate (V)

1. **Startup.** `AnchorApp.init` builds the container. If that fails, it logs the error and shows `StoreUnavailableView`, deleting nothing (ADR-001; before PLAN-002 this was a `fatalError`). Under `-ui-testing` (DEBUG only) the store is in memory. It then installs the notification delegate and categories.
2. **Seed.** `RootView.onAppear` creates `LocalSwiftDataStore(context:)` and calls `SeedData.seedIfNeeded`. Errors there are ignored via `try?` (see PERSISTENCE.md).
3. **Onboarding gate.** `showOnboarding = profiles.isEmpty`. `@Query` filters the profiles to exclude deleted ones.
   - If no profile exists, `OnboardingView` is shown as a `fullScreenCover`.
   - On completion, `createProfile` inserts a `UserProfile`, runs the seed again, saves, and calls `NotificationScheduler.refreshSoon`.
4. **Notifications.** `NotificationScheduler.refreshSoon` also runs on appear and whenever `scenePhase` becomes `.active`.
- **Tests:** none for the launch or onboarding path.

## 2. Daily checklist completion → streak (V)

1. **Trigger.** The user taps a checklist `AnchorCheckRow` (SmartTodayList on Today) or saves in Nutrition. That calls `store.toggleChecklistItem(itemID:mode:)` (`LocalSwiftDataStore.swift:65`).
2. **Toggle on.** If there is no completion event today, it runs `logChecklistCompletion`:
   - It builds an idempotency key from the clock's day and skips if a same-day event already exists.
   - It inserts a `ChecklistCompletionEvent` with `modeAtCompletion`, runs `StreakMath.recompute(item:events:)`, then saves.
3. **Toggle off.** If an event exists today, it runs `undoChecklistCompletion`:
   - It soft-deletes today's events. If there are none today, it soft-deletes the latest event instead.
   - Then it saves, recomputes and saves again.
4. **Streak rule.** `StreakMath.consecutiveStreak` counts the length of the most recent run of consecutive days.
   - A missed day leaves the last run's count showing.
   - The next completion after a gap starts a new run at 1.
5. **Which items count (PLAN-019).** Today's rows, the glance figures and its best streak use `DailyChecklistItem.today(_:mode:)`: not soft-deleted, `isActive`, and in the current mode. `fetchChecklistItems(mode:)` uses the same filter.
   - Settings → Checklist (`ChecklistSettingsView`) writes through the store: `setChecklistItem(_:active:)`, `renameChecklistItem(_:to:)` (blank names ignored), `addChecklistItem(title:)` (category `.custom`, Normal and Living alone) and `deleteChecklistItem(_:)` (soft delete, `.custom` only).
   - Turning an item off or deleting it never touches its `ChecklistCompletionEvent`s. Its streak is stored, so turning it back on shows it again. History (`fetchHistory`) lists completions of off and deleted items too.
6. **Workout at home (PLAN-019).** The workout item is `isWorkoutItem`: category `.gym` and a title without "Pre-workout" or "Post-workout", so it survives a rename (`TodayGrouping` uses the same check). At home it shows "Ticked when you log a workout", and reads "Workout" only while its title is still "Gym session" (`displayTitle(trainingPlace:)`, display only; Settings notes "Shows as Workout at home").
   - Turned-off items take no new completions: SkincareView and NutritionView skip them.
   - `logSet` and `logHomeWorkout` (flow 4) on a session dated today tick it through `logChecklistCompletion`, unless it already has an event today, live or soft-deleted. So unticking it after a logged workout holds for the day. At the gym nothing is ticked.
- **Clock.** The write path uses the injected `clock`. `StreakMath` defaults to `Calendar.current`.
- **Discrepancy (V).** `DailyChecklistItem.toggleCompletion`, `completeToday` and `undoTodayCompletion` is an older streak implementation inside the model. It has different gap semantics ("streak unchanged") and calls `Date()` directly. It has **no callers**, and `streakIncrementedOn` is only used there. See TD-006.
- **Tests:** `CompletionUndoTests`, `StreakMathTests`, `RoutineHistoryTests` (partial), `ChecklistSettingsTests` (PLAN-019), UI `testTurningOffAMSkincareRemovesItFromToday`.

## 3. Periodic tasks (living alone) (V)

1. **Source.** `PeriodicTask` has `cadenceDays`, `activeInModesRaw` and `pausesDuringAway`.
   - `store.fetchPeriodicTasks(mode:)` filters by mode and `!isDeleted`.
   - On Today they appear only when `profile.currentMode == .livingAlone` (`TodayView.swift:47`). `TasksView` lists them.
2. **Due logic.** `nextDueDate` is `lastCompletedDate + cadenceDays`. A task never completed is due now.
   - `isDueTodayOrOverdue`, `isOverdue` and `daysOverdue` decide what shows. A task counts as "severely overdue" at 3 or more days.
   - All of these use `Date()` / `Calendar.current`, not the injected clock.
3. **Completion.** `logPeriodicTaskCompletion` does an idempotent insert of `PeriodicTaskCompletionEvent`, recomputes, saves, then calls `NotificationScheduler.refreshSoon`.
   - Undo soft-deletes the event and recomputes.
   - The notification "done" action goes through the same path.
- **Tests:** `CompletionUndoTests`, `NotificationActionRouterTests`.

## 4. Mode and gym assignment (V)

- **Mode.** `AppMode` has three values: `normal`, `livingAlone`, `away`. It is stored in `UserProfile.currentModeRaw` and set by the mode switcher on Today.
  - In `.away`, Today hides the pressure card, proposals and suggestions.
  - The notification plan skips gym, task and movement reminders.
- **Gym split.** `GymDay.split(for:schedule:)` maps the weekday from `Calendar.current` to a `GymScheduleDay`. Weekdays with no entry count as `.rest`.
  - Seven `GymScheduleDay` rows are seeded.
  - At the gym, WorkoutView and CompactGymLogger log sets through `store.ensureWorkoutSession` and `store.logSet`.
  - `WorkoutProgression` derives increase and deload hints (gym only).
- **Home workout log (PLAN-019 P19-D, task 6).** At home there is no program: PLAN-016's ladders, variation hint and Switch are gone, and fresh installs seed no home exercises (existing home rows stay, unused until logged).
  1. **Open.** Today's Workout section (workout days, not Away) shows "Log workout", which presents `WorkoutLogSheet`; the Workout screen at home shows the same `WorkoutLogForm` inline, with the Undo banner. The workout reminder's Log workout opens that screen (flow 9).
  2. **Same as last time.** `store.rememberedHomeExercises()`: each live home `Exercise` with at least one set, its last session's sets (today's included), most recent first. Ticking one copies those sets.
  3. **Something else.** `WorkoutTextParser.parse` (pure, `Domain/WorkoutTextParser.swift`) splits the text on lines and commas and reads each piece as one of a fixed set of formats ("3 sets of 12 squats", "squats 3x12", "plank 3 x 45 sec", "20 min cardio", …) into `ParsedEntry` (name, sets, reps or seconds). A bare number after a name ("plank 45") needs a unit. Bounds: at most 50 sets, 1000 reps or 86,400 seconds; anything larger, or past `Int`, is unreadable. Anything else is shown back verbatim as unreadable, and so is an entry whose name is already logged in the other unit ("“Squats” is logged in reps."). Save stays off while any piece is unreadable or nothing is chosen.
  4. **Save.** `store.logHomeWorkout(_:)` writes into today's session that has no weighted sets (any split; a new one is `.rest`), so a gym session the same day stays the gym's: weight 0, set numbers after any already logged under that name today. Names go through `HomeExerciseNames.savedName`: a gym exercise's name (any case) becomes "<Name> at home", so the gym's history and prefill never see home sets; then a home exercise's name in any case is reused; a new one creates a home `Exercise` on `.rest` (outside every split's list) with `targetSetCount` = sets and `repRangeHigh` 0 when timed, else the reps. It then ticks the workout item (flow 2) and refreshes reminders, which drops today's workout reminder.
  5. **Undo** (`UndoToken.homeWorkout`, "Logged Squats, Plank"): `undoHomeWorkout` deletes the save's sets and the session it started (a hard delete: the Swift-side `isDeleted` reads of `setLogs` miss soft deletes, TD-019), and, if the save ticked the workout item, deletes that completion event too and recomputes the streak. Undo isn't your untick, so logging again the same day ticks it again; your own untick (a soft-deleted event) still holds for the day. Created exercises stay; with no sets they aren't offered. The form reloads its lists when the Undo token changes.
  6. **Timed sets.** `Exercise.isTimedHold`: home and `repRangeHigh` 0, or one of PLAN-016's four hold names. History (`timedHomeExerciseNames`) formats those sets in seconds; a home log's History row reads "Plank · 30 s, Squats · 12 reps", without the `.rest` split.
- **Tests:** `WorkoutTextParserTests`, `HomeWorkoutLogTests`; UI `testLoggingATypedHomeWorkoutTicksWorkoutAndShowsInHistory`, `testSwitchToHomeShowsTheHomeWorkoutOnToday`. None for gym split or progression.

## 5. Late-night mode and day boundary (V)

- **Day boundary.** "Today" runs from midnight to midnight in the calendar's time zone. There is no custom rollover hour.
- **Turning it on.** `TodayBottomBar`'s toggle calls `profile.activateLateNightMode`. It then saves directly with `modelContext.save()` and calls `refreshSoon`.
- **Reset.** `resetLateNightIfNeeded` clears the flag when `lateNightActivatedOn` is not today. It runs on Today's appear and whenever the app becomes active, so the flag clears on the first foreground after midnight.
- **Effects.**
  - `TodayGrouping.bucket` hides evening items.
  - `NotificationPlanner` uses softer bedtime copy.
- **Tests:** none specific. `NotificationPlannerTests` may cover the bedtime copy (U).

## 6. Quick capture → schedule (V)

1. **Trigger.** The + button (bottom bar or accessory) sets `AnchorCapturePresentation.showCapture`, which opens `QuickCaptureSheet`.
2. **Parse.** `CaptureInterpreter.interpret` turns the text into a `CaptureDraft`. This is local parsing only. If the user re-parses, fields they already edited are kept.
3. **Confirm.** `CaptureCoordinator(repository: store, clock:)` inserts Activity, PlanTask, TimeBlock or DayException records plus a `ScheduleChangeEvent`.
   - The result is an `UndoToken`, which goes to `UndoCoordinator`.
4. **Edit and shift.** `ScheduleItemEditor` updates, removes or shifts timeline items through the coordinator. Each change is recorded as a `ScheduleChangeEvent`.
- **Tests:** `CaptureInterpreterTests`, `CaptureCoordinatorTests`, `ScheduleRepositoryTests`.

## 7. Schedule pressure → replan proposal → apply/undo (V)

1. **Proposal.** `TodayView` asks `ProposalCoordinator` for pressure (`AvailabilityCalculator`) and for a proposal (`PlannerEngine.propose`).
   - **Since PLAN-005:** the day runs from wake to wind-down (`SleepWindow`), not 6:00–23:00. Open statuses and an extended in-progress block are taken time. Deferred items go to the first free slot tomorrow after wake. Items with no slot are listed as `unfit` ("doesn't fit").
   - **Stability:** no proposal for shifts under 15 minutes, and an item moved by an accepted proposal isn't moved again until a newer trigger (a status, an extension, a sleep-schedule change).
2. **Review.** `ScheduleChangePreview` shows the proposal. The user explicitly applies or dismisses it.
3. **Apply.** Applying writes the TimeBlock changes and `ScheduleChangeEvent`s, and returns an `UndoToken`. Undo reverses it through the coordinator.
- **Auto-apply.** None was found on this path. Other paths: U, see SYSTEM.md.
- **Tests:** `PlannerEngineTests`, `AvailabilityCalculatorTests`, `ProposalCoordinatorTests`, `ReplanningScenarioTests` (brief scenarios 1–6 and 14), `SleepWindowTests`.

## 8. Evidence-based suggestions (V)

1. **Evaluate.** `SuggestionCoordinator.evaluate` gathers facts from the store, then:
   - `ObservationEngine.observe` turns facts into observations
   - `SuggestionEngine.suggest` turns observations into a suggestion
   - the result is persisted as a `RoutineSuggestionRecord`, which carries evidence and confidence
2. **Respond.** Today shows `EvidenceSuggestionCard` or `SmartSuggestionCard`.
   - **Accept** creates a `LearnedPreference` that stores `rollbackJSON`.
   - **Dismiss** or **suppress** records a `SuggestionResponseEvent`.
   - **Undo** of an accept is supported.
3. **Insights.** `InsightsView` lists learned preferences, lets the user reset them, and has the per-type toggles from `SuggestionPreferences`.
4. **Execution patterns (PLAN-008 M1).** `LocalSwiftDataStore.executionFacts(now:)` (`Services/ExecutionFactsRepository.swift`) reads goal-session blocks (Add time from `ScheduleChangeEvent`, Done from `ActivityCompletionEvent`), evening exercise blocks with the Working / Meeting / Running late statuses and "work ran late" exceptions that covered their start, and delivered reminders with whether a response or the thing itself followed within 60 min. `ObservationEngine.executionObservations` (`Domain/ExecutionObservations.swift`) finds at most one of each: sessions running over (→ the goal's session length), best time of day (→ the goal's best time, 28-day window), evening workouts missed after late work (→ Fitness to morning), and an ignored reminder type (→ that type off; bedtime and the briefing are never offered). The Fitness goal's time is left to the workout patterns; a snoozed reminder's second delivery isn't counted again; workouts count as "after late work" from 17:00. The observation carries its subject; Accept applies it and stores the old and the applied value in `rollbackJSON`; Undo restores only while the value is still the applied one, so a later edit of yours is kept. An Accept that would change nothing is set aside like Not now. Only future planning reads the goal values. **Screens (M2):** the same card and detail sheet; for a goal suggestion Edit adjusts the proposed length (stepper) or part of day in `SuggestionEditSheet`, and `accept(_:editedSubject:)` applies it only to the same goal or reminder type (logged as Edited); for a reminder suggestion Edit opens `NotificationSettingsView`. A no-op Accept shows a note instead of Undo. Insights has a switch per new type. **Review changes (M3):** each observation has a target key (pattern plus goal or reminder type); Accept, Not now, Undo and reset act on that target only, so another goal or type can still be suggested, one at a time; records and preferences without a key (saved before M3) still silence their whole pattern. The patterns return every candidate, best first. Accept first checks the goal still has the value shown (or the proposed one); if not, nothing changes and Today says "Your goal changed. Check the new suggestion." and refreshes. Best time of day looks back 21 days. The briefing can be offered off while its wake alarm is off; opening the Morning sheet answers that day's briefing (an in-app `.opened` event, once a day). Deliveries include those inferred from the notification ledger (flow 9).
- **Tests:** `ObservationEngineTests`, `SuggestionCoordinatorTests`, `ExecutionIntelligenceTests`.

## 9. Notification scheduling and response (V, PLAN-003)

1. **Triggers.** `refreshSoon` waits 300 ms and merges a burst into one `refresh(context:)`. It is called from:
   - launch and foreground (`RootView`)
   - settings and mode changes
   - periodic and activity completions and undo
   - schedule writes (`saveScheduleChanges`)
   - logged sets
   - every notification action (the bridge calls `refresh` directly)
   - background app refresh (`BackgroundRefresh`, `.backgroundTask(.appRefresh)`; iOS decides when it runs)
2. **Refresh** (`NotificationScheduler.refresh`):
   - Syncs delivery history: records a `.delivered` outcome for each delivered `anchor.*` notification that doesn't have one yet.
   - Builds the planner inputs:
     - profile, preferences, gym schedule and periodic tasks (due state from the injected `now`/`calendar`)
     - timeline blocks for the next 7 days (`timelineBlocks`: role, and done when completed, skipped or the task is closed)
     - gym-suppressed days (`gymSuppressedDays`: a workout with at least one set, or a gym reminder skipped)
   - `NotificationPlanner.plan` produces **one-shot** requests over a rolling horizon:
     - Gym, bedtime, blocks and tasks are planned 7 days ahead; movement 2 days ahead.
     - Identifiers are stable per occurrence: `anchor.<kind>.<key>.<yyyyMMdd>`.
     - Gym fires 10 minutes before the day's first open exercise block, otherwise at `gymHour` on gym weekdays. Nothing on trained or skipped days.
     - Busy blocks get a reminder 10 minutes before they start, in every mode.
     - Movement breaks are suppressed inside non-buffer blocks.
     - Quiet hours delay everything except bedtime and block-timed reminders.
     - Walk nudges (PLAN-016): see flow 18.
     - Capped at 48: movement and walk nudges are dropped first, then the latest reminders.
   - `NotificationPlanner.reconcile` diffs the plan against pending requests:
     - removes planner-owned requests that aren't in the plan (including the weekly identifiers of older builds)
     - adds new or changed requests
     - leaves unchanged requests, snoozes and other apps' requests alone
   - Requests are added only when authorized. Authorization is asked once, when the status is `.notDetermined`. Failures are logged to `AnchorLog.notifications`.
   - **Ledger (PLAN-008 M3).** `NotificationLedger.record` writes a `NotificationEvent` with outcome `.scheduled` for each planned request that is now pending (once per request and fire time), and `.withdrawn` for one the refresh removed before its time, or for everything pending while notifications aren't authorized. `inferredDeliveries` counts a scheduled request as delivered once its time passed, unless the next ledger entry for it came before that time. Only the execution-intelligence facts read this; snoozes are not in it.
3. **Respond** (`NotificationCenterBridge`, then `NotificationActionRouter`). Each request carries a `NotificationPayload` in `userInfo`: kind, reason, related IDs, planned time and category.
   - **gym** (Start, +15, Skip): Start records `.started` and opens the Workout tab through `DeepLinkInbox`. Skip records `.skipped`, and the next refresh drops the day.
   - **gym at home** (PLAN-019 P19-D; category `anchor.gym.home`, action Log workout only): same days, time, suppression and follow-up as the gym reminder. The fallback reminder reads "Workout time" / "Log what you did today — tick or type it."; one that follows an exercise block keeps the block's wording. Log workout records `.started` and opens the Workout screen, which at home is the workout log (flow 4).
   - **block** (Done, +15, Skip): Done calls `logActivityCompletion` (the same write as Today). Skip records `.skipped`.
   - **bedtime** (Winding down, +15): records `.completed` only; at bedtime it also logs going to bed (PLAN-010).
   - **wake check, sleep question:** see flow 15 (PLAN-012).
   - **periodic task** (Done, Snooze, View): Done logs the completion.
   - **movement and task batch:** Snooze, View.
   - **walk** (Done, Later, Skip today): see flow 18 (PLAN-016).
   - Snoozes keep the payload. There is one per original request (`anchor.snooze.<original>`), and bedtime snoozes ignore quiet hours.
   - Outcomes record the payload's planned time. Unknown kinds never write completions.
   - Every action records the delivery if it is missing, then reconciles.
4. **Status.** `NotificationScheduler.status` gives on, not asked yet, denied in Settings, or all off, plus the next reminder. `NotificationSettingsView` shows it, with Open iOS Settings and Allow reminders actions. Today shows `RemindersOffBanner` when `needsAttention` (permission denied or not yet asked), which links to the same screen.
- **Follow-up, "Still on?" (PLAN-012).** One per gym or block-start reminder (setting `followUpEnabled`, default on). It is pre-scheduled, not created after the reminder fires:
   - **Planned** with the same planner pass, for every gym or block reminder whose time plus 20 minutes is ahead and within the next 24 hours (reminders that fired within the last 20 minutes still count). Identifier is the original's plus `.again`; the title starts "Still on?"; same actions and category. A block whose end falls before the follow-up gets none. A follow-up is never itself followed up. Because of the pre-scheduling, these reminders roughly double their pending requests against the cap of 48 (TD-021).
   - **Answered by** any response to the original or to the follow-up (`opened`, `completed`, `snoozed`, `dismissed`, `skipped`, `started`, swipe-away included), read from the ledger by `NotificationScheduler.answeredIdentifiers`. The next refresh then removes the pending follow-up. The follow-up's own response is stored under the original's identifier, and `.again` deliveries are not counted as separate reminders by the execution facts.
   - **Not moved out of quiet hours** (TD-023).
- **Interruption level:** gym and block reminders request `.timeSensitive`. Without the capability (D-03) iOS delivers them as normal.
- **Tests:** `NotificationPlannerTests`, `NotificationSchedulerTests` (scheduler and bridge against `FakeNotificationCenter`), `NotificationActionRouterTests`.
- **Not verifiable in the simulator:** real delivery timing, background refresh scheduling, lock-screen actions, Focus behavior.

## 10. History (V)

- **Source.** `HistoryView` calls `store.historySnapshot` and `heatmapCounts`. These use `HistoryInsightQuery`, which works on Sendable value inputs built from the completion and activity events.
- **Filtering.** `HistoryComposer` filters the entries.
- **Tests:** `HistoryInsightQueryTests`, `RoutineHistoryTests`.

## 11. Status → occupancy → proposal (V, PLAN-005)

1. **Set.** Today's `StatusLine` opens `StatusSheet`. One tap on a status calls `startStatus` (`StatusRepository`), which ends any open status and inserts a `StatusEvent`. Occupying statuses get `expectedEndAt` from the chip; "Not sure" is 60 minutes.
2. **Occupancy.** `ProposalCoordinator` reads statuses overlapping the day. Each open occupying status is busy from its start to its estimate (at least until now). Breaks are not busy time; running late is.
3. **Proposal.** Today refreshes the proposal. Anything that collides is proposed later, or listed as not fitting. Nothing moves until you Accept (P3-B).
4. **Check-in.** Once the estimate passes, the line asks "Still going?" (+30 min / Done).
5. **Undo.** Every action registers `UndoToken.Kind.status(StatusChange)`, which restores exactly: the started status is soft-deleted, an ended one reopens, an estimate goes back.
- Exercising set against an exercise block logs that block done (undone with it).
- **The item in Now:** a status set against it that continues it (Working, Studying, Exercising) keeps it fixed for planning; one that replaces it (meeting, travelling, running late, unavailable, something else) may propose moving it. Your decision, 2026-12-06.
- **Tests:** `StatusRepositoryTests` (16), UI test `testSetAStatusThenUndo`.

## 12. Now actions (V, PLAN-005)

From Now's Adjust menu (`TodayView` → `NowActions`):
- **Extend** (+15/+30) moves the block's end (`ScheduleChangeEvent` reason "Extended"). While you're in it, the block is immovable, so what comes next is proposed later.
- **Pause** starts a Break status against the item. **Resume** ends it; after 5 min or more, Today offers to add the paused time (`NowOffer.extend`).
- **Done for now** ends the block now and logs it done for the time spent. With 5 min or more left, Today offers "Plan it" (`NowOffer.scheduleRest`), which creates a block for the rest in the first free slot at least 30 min later (`slotForRemainder`), today or tomorrow after wake, never past the task's deadline.
- Each action registers `UndoToken.Kind.nowAction(NowActionChange)`: block times, completion, status and created block are all reversed.
- **Wind-down row:** Later shows tonight's wind-down, bedtime and wake from `ProposalCoordinator.tonight(now:)`.
- **Tests:** `NowActionsTests` (14), UI test `testExtendNowThenUndo`.

## 13. Goals → week plan → sessions → progress (V, PLAN-006)

1. **Create.** Goals tab → "+" → Interview preparation (preset with 7 editable topics) or Blank goal → `GoalEditorView` → `createGoal`, which also creates the goal's own `Activity` (kind follows the goal: exercise for fitness).
2. **Plan this week.** Goal detail → `GoalCoordinator.weekPlan(goalIDs:now:)` reads the week's remaining days (today from now to tonight's wind-down; later days from wake), what is taken (blocks, exceptions, constraints, open statuses) and the goal's sessions done or still ahead. `GoalPlanner` proposes the rest. `GoalWeekPlanSheet` previews it; nothing is written until Add (P4-C).
3. **Accept.** `apply` creates `.task` blocks owned by the goal's activity, with `goalID`, `goalTopicID` and `goalSessionKind`, all or nothing. Undo (`UndoToken.Kind.goalSessions`) soft-deletes them.
4. **Today offer** (P4-C, P4-D). When the app isn't in Away mode, `todayOffer(now:excluding:)` picks the first goal with offers on that is behind for the week, has no session today and isn't past its target date, and plans one session today. There is no offer while today has schedule pressure (the pressure notice shows instead) or for a resting Fitness goal. Today shows it after a replan proposal: Add (undoable, re-planned first) or Not now, which hides that goal's offer until tomorrow (`@AppStorage("goalOffer.dismissed")`). It stays until answered; nothing builds up across days.
5. **In Today.** Goal blocks show the goal's title with "Study · Trees and graphs" (kind · topic) in the row and in Now. Done logs an `ActivityCompletionEvent` as for any block. After a mock interview, `SessionNoteSheet` asks how it went; Skip is fine, Save writes `ActivityCompletionEvent.note`.
6. **Progress.** `weekProgress` counts completed sessions (for fitness, a day with a logged set counts too); lapsed sessions don't count and leave no backlog. Topic study is derived from completed sessions on that topic, so undoing a completion undoes the study. Goal detail and Progress's Goals section show sessions against the target, time and topics covered; no missed counts.
7. **Fitness goal** (P4-F). `ensureFitnessGoal` runs at every launch and when the gym split changes in Settings. While every gym day is Rest the goal is resting (`isRestingFitnessGoal`, derived): not planned, not suggested, shown as paused. Its sessions are exercise blocks, so the gym reminder follows them. Goal detail links to the Workout screen.
- **Tests:** `GoalDomainTests`, `GoalPlannerTests`, `GoalRepositoryTests`, `GoalCoordinatorTests`; UI tests `testCreateAnInterviewGoalAndAcceptItsWeek`, `testFinishAMockInterviewAndLeaveANote`.

## 14. Morning briefing → notification, alarm, Today (V, PLAN-007)

1. **Compose.** `LocalSwiftDataStore.morningBriefing(for:now:)` (`Services/BriefingRepository.swift`) reads the night (`ProposalCoordinator.tonight` for the evening before), blocks with roles, deadlines, due house tasks, the gym day and goal titles once, and `MorningBriefingComposer` (pure) builds at most six items in a fixed order (P5-A). An empty day gives "A clear day." or the goals line.
2. **Deliver.** On every notification refresh, `BriefingAlarmPlanner` gives one briefing time per morning over the 7-day horizon: wake, moved later after late work, plus the 0–60 min offset (P5-C). `NotificationPlanner` adds one `morningBriefing` notification per morning (category `anchor.briefing`, View only, quiet hours don't move it). `BriefingAlarmScheduler.sync` keeps one Stop-only AlarmKit alarm per morning in step, except in Away mode (P5-F); it never prompts.
3. **Alarm offer** (P5-B). A new install answers it as the last setup step (`BriefingAlarmOfferStep`); an existing install sees a one-time card in Today (`today.alarmOffer`) while the briefing and alarm are on, the card is unanswered and AlarmKit isn't authorized. Either answer goes through `BriefingAlarmScheduler.answerOffer`: it sets `briefingAlarmCardAnswered`, sets `briefingAlarmEnabled` to the answer, asks AlarmKit only on Allow, then refreshes.
4. **Today** (P5-D). The Morning section shows from this morning's wake until 12:00 (`MorningSectionRule`), unless the briefing is off or you tapped Done today (`@AppStorage("briefing.doneDay")`). It shows the first three items and "Full briefing · N more"; the sheet recomputes the briefing when it opens.
5. **Notification tap.** `NotificationCenterBridge` sets `DeepLinkInbox.briefingRequested`; `ContentView` switches to Today, and `TodayView` clears the flag and opens the sheet once a profile exists. A read-only detail sheet gives way to it; an open editor isn't interrupted (Today with its Morning section is underneath). The section and card also refresh when the day changes while Today stays open.
- **Tests:** `MorningBriefingTests`, `BriefingAlarmTests`, notification planner and scheduler cases, `SchemaMigrationTests` (V4); UI tests `testOpenTheMorningBriefingThenDone`, `testNotNowOnTheAlarmOfferLeavesTheAlarmOff`.

## 15. Wake check, backup alarm and sleep question (V, PLAN-012)

1. **Settings** (schema V6, `NotificationPreferences`): `wakeCheckEnabled`, `wakeCheckDelayMinutes` (5 to 30, default 10) and `sleepQuestionEnabled`. `WakeCheckUpgrade` sets the first and third from the alarm setting once per install, so existing installs without the alarm get neither. Wake check and backup alarm also need the briefing on, the wake alarm on, and a mode other than Away (`BriefingSettings.wakeCheck`). The sleep question needs the briefing on, and comes in every mode.
2. **Plan.** `NotificationScheduler.morningFollowUps` builds a `MorningFollowUp` per morning from the ledger and statuses: that morning's alarm time, the "10 more minutes" count, when "I'm up" (or opening the wake check) was answered, and whether the night before has a bedtime. The morning is read from the identifier's day stamp, so an answer after midnight still belongs to its morning. `NotificationPlanner.followUpNotifications` then plans:
   - **Wake check** ("Are you up?"; *I'm up*, *10 more minutes*) at alarm + N minutes, plus 10 for each "10 more minutes". No quiet-hours move.
   - **Sleep question** ("When did you get to sleep?"; *On time*, *About an hour late*, *Enter time*) for a morning whose night has no bedtime: 10 minutes after the wake check, or a minute after "I'm up", or 10 minutes after the alarm when there is no wake check. Dropped once a bedtime is logged by any route.
   - **Backup alarm**: an AlarmKit alarm 5 minutes after the wake check, for the first 2 mornings that have one. `BriefingAlarmScheduler.sync` (end of every refresh) keeps it in step and reconciles by minute. It is only scheduled when notifications are allowed to schedule, and the wake-check text promises it only when alarm permission is granted and the last sync did not fail.
3. **Answers.** *I'm up* records a `.completed` ledger row for the wake check; the refresh the bridge runs afterwards cancels the check and the backup alarm, so this works with the app closed (Unknown on a device). *10 more minutes* records a `.snoozed` row; the planner moves the check and the backup by 10 minutes. It is offered a third time but does nothing (TD-026).
4. **Sleep answers** all end in `LocalSwiftDataStore.logBedtime(at:)`, which stores a `StatusEvent` of kind `asleep` for the night that time belongs to, always ended (at that night's usual wake, or now if that is earlier). It does nothing if the night already has a bedtime or the time is in the future. Going to bed from Today uses the same kind of record.
   - *On time*: the usual bedtime of the night before that morning. *About an hour late*: an hour after it.
   - *Enter time*: the bridge passes the typed text (`UNTextInputNotificationResponse`) to the router, `CaptureInterpreter.clockTime` reads it (a bare hour 0 to 23 is accepted), and `LocalSwiftDataStore.typedBedtime` places it. A time with no am/pm that falls after the usual wake or after now is read as the evening before; an unmarked 12:xx is read as just after midnight (not when the text contains "pm"). It is accepted only from 6 hours before the usual bedtime until the usual wake. Otherwise the question is asked once more, a minute later, with "I couldn't read that"; a second failure is dropped (`dismissed`).
5. **In the app.** `needsSleepAnswer` shows the same question in Today's Morning section (which shows until midday, unless you tapped Done) when the night has no bedtime and the question is on. `SleepQuestionSheet` offers the same two buttons and a time picker, and logs through `logBedtime` with an Undo notice. A picked time after that morning's usual wake shows "Counts as last night's sleep." If nothing was logged, the sheet stays open and says "That time isn't in last night. Pick another." (TD-026 notes this also shows when the night is already logged), or, for a pm time before the night's window (read as the afternoon before), "After noon counts as a nap, not last night's sleep." `logBedtime` refuses anything earlier than 6 hours before that night's usual bedtime.
6. **Stored where:** bedtimes in `StatusEvent`; every answer, "10 more minutes" and delivery in `NotificationEvent` (the ledger); nothing new beyond the three settings.
7. **Going to bed after a night up** (V, PLAN-019 P19-A). One rule in `StatusRepository` decides which night a bedtime counts toward: `bedNightDay(at:)` / `bedNights(since:)`. A bedtime after the usual wake and before 12:00 is last night's when last night has no other bedtime; otherwise it keeps its usual night (`usualNightDay`, unchanged for other callers). So a 07:30 bedtime after a 01:00 one still counts toward tonight, as before. `inBedSince`, `bedLoggedNights` (sleep question, wake-check follow-ups), `bedtimeCueDaysAnswered`, `logBedtime` and History all use it.
   - **Going to bed** then (`countsAsLastNight`): the sleep question (Today's Morning section → sheet) adds "Going to bed now", and the "Going to bed" Shortcut works (`isAfterMidnightOfTonight` is true). Both log it through `goToBed`; the sheet's Undo notice says "Bedtime logged for last night", and Today's Tonight then shows last night's row as "In bed at 7:30 AM". Until then Today has no Tonight row and the Later wind-down row offers no button. A bedtime reminder tapped after the wake only acknowledges (`isBedtime` unchanged, your ruling 2026-12-11). After noon it counts toward tonight as before. Any wind-down row shows "In bed" while a sleep is open.
   - **Ending it.** A sleep that counts as last night's isn't ended at the wake: you end it (status line → End In bed), or it ends 10 hours after it started (`daytimeSleepHours`, a `shortcut:`). One that counts toward tonight (last night already logged) ends at tomorrow's wake, as before.
   - **Reminders wait.** While a sleep that counts as last night's is open, `daytimeSleepEnd()` goes to `NotificationPlanner.plan(asleepUntil:)`, which drops gym, block (with follow-ups), movement, walk and house-task reminders due before then. Bedtime, the briefing, the wake check, the sleep question and the alarms are kept. Ending the status refreshes, so what's still ahead comes back. There was no earlier "while asleep" rule: an asleep status isn't busy time (flow 11), so it never moved or held reminders.
   - **Not changed:** a typed answer to the notification ("Enter time") is still accepted only up to the usual wake (`typedBedtime`, `shortcut:`).
- **Tests:** `NotificationPlannerTests`, `BriefingAlarmTests` (including the bridge with a fake alarm client), `NotificationActionRouterTests`, `NotificationSchedulerTests`, `StatusRepositoryTests` (`logBedtime`, `typedBedtime`, window edges), `CaptureInterpreterTests` (`clockTime`), `ExecutionIntelligenceTests`, `SchemaMigrationTests` (V6); UI tests `testAnswerTheSleepQuestionThenUndo`, `testWakeCheckDelayAppearsOnlyWhileAskIfImUpIsOn`, `testGoingToBedAfterANightUpLogsLastNight` (runs the app with `TZ` set to a zone where it is 9 AM).
- **Not verified on a device (U):** a typed answer from the lock screen, the backup alarm ringing with the app closed, *I'm up* stopping it, behavior under Focus, and how many alarms AlarmKit allows one app (`maximumLimitReached` is handled, the limit is unknown; TD-022).

## 16. Shortcuts, Siri and the Action button (V, PLAN-018)

1. **Intents** (`Intents/AnchorIntents.swift`, in the app target): *Going to bed*, *I'm up*, *Start workout* and *Log status* (any status except asleep and custom, with optional minutes). `AnchorShortcuts` lists them for Shortcuts, Siri and the Action button. They run in the app's process and open the store through `AnchorContainer.shared`; if it failed, they say the store couldn't open and write nothing.
2. **Writes** (`Intents/ShortcutActions.swift`) go through the same store functions as the app's own controls:
   - *Going to bed*: `goToBed()`, as on Today. Before tonight's wind down it does nothing and says to open Anchor to go to bed early (Today asks first).
   - *I'm up*: builds the same `NotificationActionRequest` as the wake check's *I'm up* action and passes it to `NotificationActionRouter`, so the ledger row and the cancel of the check and backup alarm match section 15. It does nothing if this morning has no wake check scheduled, if it was already answered, or if it is more than `NotificationPlanner.imUpEarliestHoursBeforeAlarm` (2) hours before the alarm (so a late-night press doesn't cancel the morning).
   - *Start workout*: `ensureWorkoutSession` for today's split. On a rest day or in Away mode it writes nothing.
   - *Log status*: `startStatus`, as the status sheet. Unlike the sheet, it never marks a workout block done when the status is Exercising.
3. **After a write,** each intent runs `NotificationScheduler.refresh` (no permission prompt). *Start workout* sets `DeepLinkInbox.requestedRoute = .workout` when a session starts, and `todayRequested` only on a rest day or in Away mode; `ContentView` consumes them when the app opens.
- **Tests:** `ShortcutActionsTests` (10). The intents themselves, Siri phrases and the Action button are not tested (U); the Today switch is not tested in a running app.

## 17. Widgets and Live Activity (V, PLAN-018)

1. **Snapshot.** At the end of every `NotificationScheduler.performRefresh` (app-active, every write on Today through `refreshSoon`, intents, background refresh), `WidgetSnapshotWriter` builds a `WidgetSnapshot` (Now, Next, status, goal progress) from `todaySnapshot` and writes it as JSON into the app group, reloading the widgets only when the content changed. `later` (PLAN-019) holds today's timed items after Next from `todaySnapshot.later`, at most 5, none in Away; it is optional, so a file written before it decodes (version stays 1).
2. **Large widget (PLAN-019).** `NowWidget` also supports `.systemLarge`: `NowLargeWidgetView` with Now, Next and the `later` rows that haven't started at the entry's time. "… left" and the bar are `Text(timerInterval:)` / `ProgressView(timerInterval:)`, so they tick between entries. `timelineDates` includes each later item's start and end (midnight rule and 8-entry cap unchanged). **Extension.** `AnchorWidgets` reads only that file (missing or another version = empty state) and the Live Activity's own state. It never opens the store (ADR-002).
3. **Live Activity.** Right after the snapshot, `LiveActivityController.sync` applies `LiveActivityDecision.decide`:
   - One activity, for the current item when it is a time block (not a buffer) with an end ahead; never in Away or with Live Activities turned off. Extra activities are ended.
   - Started at most once per block (`liveActivity.startedBlockID` in UserDefaults), so one swiped away does not come back; started only while the app is active.
   - Updated on a new end (+15, Add 30) and on Pause / Resume (shows "Paused").
   - Ended on Done and Done for now (the completed block leaves `todaySnapshot`), when nothing is current, and at the first refresh after the end. `staleDate` is the end; once stale the extension shows "Ended" and hides the buttons. No refresh runs at a block boundary while the app stays in the foreground.
4. **Buttons.** *Done* and *+15* are `LiveActivityIntent`s (`Shared/NowActivityIntents.swift`). `perform()` runs in the app's process (iOS launches it in the background if needed): `ShortcutActions.completeNowBlock` / `extendNowBlock` find the current item for that block as Today does and write through `logActivityCompletion` / `NowActions.extend`; a block no longer in Now writes nothing. Then `NotificationScheduler.refresh` rewrites the snapshot and syncs the activity.
- **Tests:** `WidgetSnapshotTests`, `LiveActivityTests`. Checked on the simulator: start, +15 and Done from the lock screen. Not verified on a device (U): reload budget, relaunch from a swiped-away app on this build.

## 18. Walk nudges, the Today walk row and walks this week (V, PLAN-016 tasks 4 and 5)

1. **Settings** (schema V7, `NotificationPreferences`): `walkEnabled` (default on), `walkStepTarget` (8,000; the stepper offers 7,000 to 10,000 in 500s) and the after-lunch and evening times (13:30, 18:30), under Notifications → Walks, with "Count my steps" (`stepCountEnabled`, default off; see step 6).
2. **Plan.** The refresh passes the days whose `WalkDay` is done or skipped (`walkAnsweredDays(since:)`, from today) and, from the ledger, when Later was tapped on each nudge (`NotificationScheduler.walkLaters`: `.walk` rows with outcome `.snoozed` in the last 2 days, keyed by the original identifier; Later on a re-post is ignored). `NotificationPlanner.walkNotifications` plans, for each day of the 7-day horizon that has no answer, two nudges `anchor.walk.<hhmm>.<yyyyMMdd>` (thread `walk`, category `anchor.walk`). Not in Away.
   - **Placement (`walkTime`):** the set time, or, when it falls inside an occupied (non-buffer) timeline block, that block's end, repeated for blocks that follow on. Dropped for the day when the result is more than 90 minutes after the set time, in quiet hours, or at or after that day's wind-down (the snapshot's bedtime fields, which the scheduler sets to the sleep plan's wind-down start; with no sleep plan, bedtime minus the default 45-minute wind-down; built on the nudge's own day, and a wind-down before noon is read as after midnight).
   - **Fires once:** a nudge that already reached its time (`NotificationScheduler.walkFired`: delivered or answered, or inferred delivered from the ledger) or got a Later is not planned again, so a block added over a passed nudge can't re-post it. One moved past a block and still waiting stays planned.
   - **Later:** a re-post `<original>.later` at tap + 30 minutes under the same placement rule, category `anchor.walk.again` (Done, Skip today), so it comes once.
3. **Answers.** *Done* writes the nudge's day (from the identifier's day stamp, a Later re-post's too) as `WalkDay` done, *Skip today* as skipped (one row per day, updated in place) and records the outcome; the bridge's refresh then drops that day's remaining nudge. *Later* only records `.snoozed`. Walks are not in "Batch low-priority reminders" and get no PLAN-012 follow-up.
4. **Today.** `WalkTodayRow` is last in the open "Also today" section while `walkEnabled`: "Walk · aim for 8,000 steps" with Done and Skip today, then "Walk · done for today" (or "skipped today"). Both answers register an `UndoToken.walk(day)`; Undo soft-deletes the day's row (`clearWalk`).
5. **Progress.** `WalksProgressSection` under Goals: done days in the calendar week of now (`walksDone(inWeekOf:)`), "N of 7 days this week", while `walkEnabled`. No step average: steps are stored only on some days (step 6), so an average would mislead.
6. **Steps (task 5, P16-B).** Source: CoreMotion's pedometer on the phone (`StepCounting`, `MotionStepCounter`: `CMPedometer.queryPedometerData` from the start of today to now). No HealthKit, nothing leaves the phone. Nil when the phone can't count steps, Motion & Fitness is denied or restricted, or the query errors; nil means task 4's behaviour everywhere. Unit and UI tests get no real pedometer (`MotionStepCounter.system` is nil there; unit tests inject a fake).
   - **Turning it on:** the "Count my steps" toggle shows the explainer ("Count your steps?" / Allow / Not now). Allow makes the first query, which shows the iOS Motion & Fitness prompt; steps back turn `stepCountEnabled` on, nil leaves it off and the footer says to turn on Motion & Fitness in Settings. Opening the screen with Motion & Fitness off turns the setting off.
   - **When read:** in every notification refresh (`performRefresh`, the serialized refresh that also writes the widget snapshot: app foreground, store writes, background refresh) while `walkEnabled` and `stepCountEnabled`; and by Today on appear and on foreground for the row. iOS picks background refresh times, so a nudge can be planned from steps that are hours old.
   - **What's stored:** only today's total, in today's `WalkDay.stepCount` (`recordSteps`): updated on a day already answered (done or skipped, the answer kept), or, at or over the target on an unanswered day, a new `WalkDay` done with the count. Below the target on an unanswered day nothing is written.
   - **Planner:** `stepsToday` applies to today only. At or over the target, today gets no walk nudge. Under it, the evening nudge is "About <N> steps to go" / "A <M>-minute walk does it." (N = steps left rounded up to 100; M = N/100 minutes rounded up to 5, at least 10; `NotificationPlanner.walkStepsLeft`). The after-lunch nudge keeps its copy.
   - **Today:** "Walk · 5,200 of 8,000 steps" with a progress line and Done / Skip today; at or over the target "Walk · 8,400 steps — done for today" with a check. A skipped day, or a day marked done under the target, keeps task 4's row.

## 19. Usual day → suggested day → accept → reminders (V, PLAN-019 task 7)

- Settings → My usual day (`UsualDaySettingsView`) calls `UsualDay.ensure` when it first opens; each weekday's editor saves straight to its `UsualDay` row.
- `DayPlanCoordinator.proposal(now:)` builds `DayProposalInputs`: today's `UsualDay`, the window from this morning's wake to tonight's wind-down (`ProposalCoordinator.tonight`, so late work moves it), occupancy from `GoalCoordinator.occupied` (blocks, exceptions, hard constraints, open statuses), the workout when the split trains today (titled "Home workout" at home, "Gym: <split>" at the gym, at the gym reminder time), and `GoalCoordinator.todayRequests` (the Fitness goal left out when the workout row stands for it). `DayProposer` returns rows, what didn't fit and the wind-down info row. Nil when Away, with no usual day, or once today has `.routine` blocks.
- Today (`TodayView+DayPlan`) shows the card at the top from wake until the day's work end (18:00 on a day off), unless Away, accepted, or Not today (`DayPlanDismissal.key` in UserDefaults, a day key, also read by the briefing). With no usual day it offers Set up my usual day, with Not now. A row whose start passes now − 5 min makes Today suggest again. While the card shows, the goal offer gives way.
- Accept, or Save in the Edit sheet, calls `accept`: refuses (`DayProposer.refusal`, inline in Edit) rows starting before now − 5 min, outside wake…wind-down, or overlapping, and a day already accepted; then `createTimeBlocks` inserts every block and saves once; the save refreshes reminders. Work is a commitment; Lunch, Dinner and the workout are movable `.routine` tasks with their own activity (with a Fitness goal the workout is its session, on the goal's activity). `.routine` provenance survives moves (`updateTimeBlock` never overwrites it). Undo (`.suggestedDay`) removes all blocks in one save (`removeTimeBlocks`).
- Reminders: work, meals and goal sessions get the existing `.timeBlock` reminder, with no "Still on?" follow-up for `.routine` blocks (`TimelineBlockReminder.isRoutine`); the workout's exercise activity makes it drive the gym reminder instead. Routine blocks' reminders don't count as ignored in `ExecutionFactsRepository.reminderFacts`. A full seeded day (7 blocks) plans 12 requests for that day; the 7-day pending set was already at the 48 cap with walk nudges, and the cap drops only later days' walks and movement breaks.
- The morning briefing's body ends with "Your day is ready — N blocks. Review it in Anchor." while that morning's suggestion exists, isn't accepted and wasn't dismissed with Not today (`BriefingInputs.proposedBlocks`, built from `DayPlanSources` read once per refresh). Known limit: the line appears only when the refresh runs that morning; a briefing scheduled earlier lacks it.
- Still working: the day's last Work accepted from the suggestion, ended within the last hour and not done, stays Now with Still working and Done while nothing non-routine is current; Still working is `NowActions.extend(fromNow:)`, 30 min from max(end, now), so the PLAN-005 replan proposal moves what is movable (meals, the workout, goal sessions; commitments stay). Not offered when an asleep status overlaps that Work block. Known limit: the widget and the Live Activity don't reflect Still working; they show the next block.
- The workout row: with a Fitness goal the accepted workout block is the goal's session and carries the goal's title, not "Home workout" / "Gym: <split>". A logged home workout (`logHomeWorkout`) marks today's open `.routine` exercise block titled "Home workout" done in the same save; its Undo reopens it. A goal-session workout block isn't completed by the log.
- After a night up with last night unlogged, until noon, the Later wind-down row keeps "Going to bed", which files the bedtime as last night's (no early-bed confirmation), so it stays reachable after the Morning section is dismissed.

## Not traced (U)

- Skincare actives rotation, start to finish (`SkincareRotation.recommended(after:)` and `SkincareNightLog` writes).
- The Nutrition weight-entry flow, beyond `store.saveWeight`.
- What the Settings profile edits write, field by field.
