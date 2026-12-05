# Data Flows

**Status:** Verified baseline. Last verified 2026-12-06 at commit `8da4ee3`.
Labels: V = Verified · D = Documented · P = Proposed · U = Unknown.

Each flow below lists the trigger, who owns the state, the operation, what is read and written, any derived values, edge cases, and tests.

## 1. App launch → seed → onboarding gate (V)

1. **Startup.** `AnchorApp.init` builds the container. The app crashes with `fatalError` if that fails. It then installs the notification delegate and categories.
2. **Seed.** `RootView.onAppear` creates `LocalSwiftDataStore(context:)` and calls `SeedData.seedIfNeeded`. Errors there are ignored via `try?` (see PERSISTENCE.md).
3. **Onboarding gate.** `showOnboarding = profiles.isEmpty`. `@Query` filters the profiles to exclude deleted ones.
   - If no profile exists, `OnboardingView` is shown as a `fullScreenCover`.
   - On completion, `createProfile` inserts a `UserProfile`, runs the seed again, saves, and calls `NotificationScheduler.refreshSoon`.
4. **Notifications.** `NotificationScheduler.refreshSoon` also runs on appear and whenever `scenePhase` becomes `.active`.
- **Tests:** none for the launch or onboarding path.

## 2. Daily checklist completion → streak (V)

1. **Trigger.** The user taps a checklist `TaskCard` (SmartTodayList on Today) or saves in Nutrition. That calls `store.toggleChecklistItem(itemID:mode:)` (`LocalSwiftDataStore.swift:65`).
2. **Toggle on.** If there is no completion event today, it runs `logChecklistCompletion`:
   - It builds an idempotency key from the clock's day and skips if a same-day event already exists.
   - It inserts a `ChecklistCompletionEvent` with `modeAtCompletion`, runs `StreakMath.recompute(item:events:)`, then saves.
3. **Toggle off.** If an event exists today, it runs `undoChecklistCompletion`:
   - It soft-deletes today's events. If there are none today, it soft-deletes the latest event instead.
   - Then it saves, recomputes and saves again.
4. **Streak rule.** `StreakMath.consecutiveStreak` counts the length of the most recent run of consecutive days.
   - A missed day leaves the last run's count showing.
   - The next completion after a gap starts a new run at 1.
- **Clock.** The write path uses the injected `clock`. `StreakMath` defaults to `Calendar.current`.
- **Discrepancy (V).** `DailyChecklistItem.toggleCompletion`, `completeToday` and `undoTodayCompletion` is an older streak implementation inside the model. It has different gap semantics ("streak unchanged") and calls `Date()` directly. It has **no callers**, and `streakIncrementedOn` is only used there. See TD-006.
- **Tests:** `CompletionUndoTests`, `RoutineHistoryTests` (partial). There is no direct `StreakMath` test.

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
  - WorkoutView and CompactGymLogger log sets through `store.ensureWorkoutSession` and `store.logSet`.
  - `WorkoutProgression` derives increase and deload hints.
- **Tests:** none for gym split or progression.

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
2. **Review.** `ScheduleChangePreview` shows the proposal. The user explicitly applies or dismisses it.
3. **Apply.** Applying writes the TimeBlock changes and `ScheduleChangeEvent`s, and returns an `UndoToken`. Undo reverses it through the coordinator.
- **Auto-apply.** None was found on this path. Other paths: U, see SYSTEM.md.
- **Tests:** `PlannerEngineTests`, `AvailabilityCalculatorTests`, `ProposalCoordinatorTests` (1 test).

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
- **Tests:** `ObservationEngineTests`, `SuggestionCoordinatorTests`.

## 9. Notification scheduling and response (V)

1. **Refresh.** `refreshSoon` (from launch, foreground, writes and settings) starts `refresh`, which:
   - removes stale requests owned by the planner (the `anchor.` prefix)
   - exits early if there is no profile or every reminder type is off
   - requests authorization lazily when the status is `.notDetermined`
   - builds a plan with `NotificationPlanner.plan`, capped by `maxPendingRequests` (24)
   - schedules `UNCalendarNotificationTrigger` requests
2. **Respond.** `NotificationCenterBridge`:
   - **willPresent:** records `.delivered` and shows a banner and sound.
   - **didReceive:** `NotificationActionRouter.handle` maps the action. Done completes the periodic task, snooze schedules `anchor.snooze.*`, and view or tap records `.opened`. Every outcome is stored as a `NotificationEvent` / `ActionEvent`. After that, `refreshSoon` runs.
- **Background tasks:** none. Reminders only change when the app runs or the user acts on a notification.
- **Tests:** `NotificationPlannerTests`, `NotificationActionRouterTests`.

## 10. History (V)

- **Source.** `HistoryView` calls `store.historySnapshot` and `heatmapCounts`. These use `HistoryInsightQuery`, which works on Sendable value inputs built from the completion and activity events.
- **Filtering.** `HistoryComposer` filters the entries.
- **Tests:** `HistoryInsightQueryTests`, `RoutineHistoryTests`.

## Not traced (U)

- Skincare actives rotation, start to finish (`SkincareRotation.recommended(after:)` and `SkincareNightLog` writes).
- The Nutrition weight-entry flow, beyond `store.saveWeight`.
- What the Settings profile edits write, field by field.
