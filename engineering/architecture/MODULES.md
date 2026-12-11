# Module and Component Inventory

**Status:** Verified baseline. Last verified 2026-12-06 at `8da4ee3`. Views, theme and tests re-verified for PLAN-004 (Phase 2) on `phase-2-ui-foundation`. Goal components added for PLAN-006 (Phase 4) on `phase-4-goals`.
Labels: V = Verified · D = Documented · P = Proposed · U = Unknown. Paths are relative to `Anchor/`.

## App shell

| Component | Source | Responsibility | Depends on | Label |
|---|---|---|---|---|
| `AnchorApp` | `AnchorApp.swift` | Uses the shared container (`AnchorContainer`). Installs the notification delegate, the notification categories and the theme. Owns `DeepLinkInbox` and registers background app refresh. | AnchorSchema, NotificationCenterBridge, NotificationScheduler, BackgroundRefresh, DeepLinkInbox, AnchorTheme | V |
| `RootView` | `Views/RootView.swift` | Owns `LocalSwiftDataStore` and `UndoCoordinator`. Seeds data, gates onboarding, refreshes notifications. | SeedData, NotificationScheduler, OnboardingView, ContentView | V |
| `ContentView` / `AppTab` | `ContentView.swift` | TabView for the 5 tabs, the Settings sheet and the capture presentation state. | Tab views, AnchorChrome | V |

## Domain (pure; imports Foundation only)

| Component | Source | Responsibility | Tests | Label |
|---|---|---|---|---|
| `SleepPlan` / `SleepWindow` | `Domain/SleepWindow.swift` | Tonight's protected sleep (wind-down, bedtime, wake) from the schedule and when work ends; late work moves bedtime, then wake. Also the plannable day. PLAN-005. | SleepWindowTests | V |
| `AnchorClock` | `Domain/AnchorClock.swift` | Injectable clock and calendar. `SystemAnchorClock` for the app, `FixedAnchorClock` for tests. | used by most coordinator tests | V |
| `AvailabilityCalculator` | `Domain/AvailabilityCalculator.swift` | Day window, occupied blocks, padding around fixed items, schedule pressure, protected buffers. | AvailabilityCalculatorTests | V |
| `PlannerEngine` (+ `Planning.swift`) | `Domain/PlannerEngine.swift` | Rule-based replan → `PlanProposal?` (moves plus `unfit`). Works inside the sleep window; defers to tomorrow after wake; 15-min threshold and one move per trigger (`PlanningHistory`). `freeSlot` finds a slot for a remainder. | PlannerEngineTests, ReplanningScenarioTests | V |
| `WorkoutTextParser` (+ `ParsedEntry`, `LoggedExercise`, `HomeWorkoutSave`) | `Domain/WorkoutTextParser.swift` | Reads a typed home workout, one entry per line or comma, into sets × reps or seconds; anything else is unreadable, never guessed. `LoggedExercise` carries an exercise's sets for "Same as last time" and its labels. PLAN-019 task 6; replaced PLAN-016's `HomeProgram`. | WorkoutTextParserTests, HomeWorkoutLogTests | V |
| `CaptureInterpreter` (+ `CaptureDraft.swift`) | `Domain/CaptureInterpreter.swift` | Local regex parsing of free text into a draft. Keeps edits the user already made. No NLP, LLM or network. | CaptureInterpreterTests | V |
| `ObservationEngine` | `Domain/ObservationEngine.swift` | Turns facts into `[RoutineObservation]`. | ObservationEngineTests | V |
| Execution patterns (PLAN-008) | `Domain/ExecutionObservations.swift` | Plain facts (`GoalSessionFact`, `EveningWorkoutFact`, `ReminderFact`) and the four pattern rules, as an `ObservationEngine` extension. Pure. | `SuggestionPolicy`, `SuggestionCopy` | V |
| `SuggestionEngine` (+ `SuggestionDomain.swift`) | `Domain/SuggestionEngine.swift` | Turns observations into `RoutineSuggestion?`, with evidence and confidence bands. | indirectly via SuggestionCoordinatorTests | V |
| `NotificationPlanner` (+ `NotificationPlanning.swift`) | `Domain/NotificationPlanner.swift` | Builds one-shot reminders over a rolling 7-day horizon (movement: 2 days) from preferences, gym days, tasks, timeline blocks and gym-suppressed days. Handles quiet hours, batching and the cap of 48, and `reconcile` diffs against pending requests. `NotificationPlanning.swift` holds kinds, actions, categories, outcomes, `NotificationPayload`, `ScheduledNotification`, `TimelineBlockReminder` and `MorningFollowUp`. PLAN-012 adds the wake check and sleep question notifications, the one "Still on?" follow-up for gym and block reminders, and `morning(ofIdentifier:fallback:)`, which reads a morning from an identifier's day stamp. PLAN-016 adds the `walk` kind: two nudges a day in free time (`walkNotifications`, `walkTime`), Later's one re-post, and walks join movement as the first kinds the cap drops. | NotificationPlannerTests | V |
| `HistoryInsightQuery` (+ `HistoryInsights.swift`) | `Domain/HistoryInsightQuery.swift` | Builds the history insight snapshot. | HistoryInsightQueryTests | V |
| Schedule / routine enums | `Domain/ScheduleDomain.swift`, `Domain/RoutineDomain.swift` | Enums plus `RoutineCatalog` (6 skincare steps). | — | V |
| Goal domain | `Domain/GoalDomain.swift` | `GoalKind`, `GoalPreferredTime` (wall-clock windows), `GoalSessionKind`, `WeeklyTarget`, `GoalWeek` (weeks from the calendar's first weekday), topic states and `RevisionSchedule` (3, 7, 21 days), `GoalWeekProgress` (lapsed sessions don't count and leave no backlog). PLAN-006. | GoalDomainTests | V |
| `DayProposer` (+ `SuggestedDayCard`) | `Domain/DayProposer.swift` | Suggests today from the usual day: Lunch 30 min and Dinner 45 min at their times, Work around them and taken time, the workout (45 min) at its reminder time or first free after work, one session per goal via `GoalPlanner` (no gap); never before now or over sleep; names what didn't fit. `overlap` refuses edited rows. `SuggestedDayCard` decides Today's card. PLAN-019 task 7. | DayProposerTests, DayPlanCoordinatorTests | V |
| `GoalPlanner` | `Domain/GoalPlanner.swift` | Proposes a week's goal sessions on free time: spread across days, preferred time then any time, gaps around taken time, starts rounded to 5 min, topics in time order, `unfit` reported. PLAN-006. | GoalPlannerTests | V |
| `MorningBriefingComposer` | `Domain/MorningBriefing.swift` | Builds one morning's briefing from plain inputs: at most six items in a fixed order (last night if it changed, first fixed commitment, deadlines today or tomorrow, goal sessions, due house tasks as one line, gym day), "+N more", a calm empty-day line, and the one-line notification summary. PLAN-007. | MorningBriefingTests | V |
| `BriefingAlarmPlanner` | `Domain/BriefingAlarmPlanner.swift` | Briefing times (wake, moved later after late work, plus a 0–60 min offset) over the 7-day horizon; which alarms should exist (alarm on, AlarmKit allowed, not Away); reconciling scheduled alarms by minute. PLAN-007. | BriefingAlarmTests | V |
| `BriefingSettings` (wake check rules), `MorningFollowUp` | `Domain/BriefingAlarmPlanner.swift`, `Domain/NotificationPlanning.swift` | PLAN-012. `BriefingSettings` now also holds the wake check on/off and delay, and decides when a morning's wake check asks (briefing and alarm on, not Away, "I'm up" not yet tapped; delay clamped to 5–30 plus 10 per "10 more minutes") and the backup alarm times (5 minutes later, first 2 mornings). `MorningFollowUp` is one morning's state: alarm time, "10 more" count, when "I'm up" was answered, whether the night before has a bedtime. `BriefingAlarmPlanner.alarmTimes` adds the backup alarms to the main ones. | BriefingAlarmTests, NotificationPlannerTests | V |
| `TodaySnapshot`, `UndoToken`, `DurationFormatting` | `Domain/` | Value types and formatting. `TodayTimelineItem.goalContext` and `goalSessionKind` (PLAN-006) carry a goal session's kind and topic. | — | V |

## Persistence services

| Component | Source | Responsibility | Label |
|---|---|---|---|
| `DataStore` protocol | `Services/DataStore.swift` | Persistence API surface. The comment says "local-only for now". `LocalSwiftDataStore` is the only implementation. | V |
| `LocalSwiftDataStore` | `Services/LocalSwiftDataStore.swift` | `@Observable @MainActor`. Wraps `ModelContext` and `AnchorClock`. Completions, undo, workouts, weight, skincare, notification outcomes, history. | V |
| `ScheduleRepository` | `Services/ScheduleRepository.swift` | Protocol plus extension on the store: Activity, PlanTask, TimeBlock, ScheduleConstraint, DayException, ScheduleChangeEvent. | V |
| `RoutineRepository` | `Services/RoutineRepository.swift` | Extension: RoutineStep catalog, routine completions, legacy UserDefaults backfill. | V |
| `ActivityEventRepository` | `Services/ActivityEventRepository.swift` | Extension: ActivityCompletionEvent, current-activity corrections. | V |
| `SeedData` | `Services/SeedData.swift` | Seeds on first launch and runs idempotent backfills on every launch (including `ensureSleepSchedule`). | V |
| `StatusRepository` | `Services/StatusRepository.swift` | Extension: current status, start (ends the previous one), end, "still going", undo. `StatusChange` describes one action for undo. PLAN-005. | V (StatusRepositoryTests) |
| `WalkRepository` | `Services/WalkRepository.swift` | Extension (PLAN-016): the day's `WalkDay`, `setWalk` (one row per day), `clearWalk` (undo, soft delete), `walkAnsweredDays(since:)`, `walksDone(inWeekOf:)`, `recordSteps` (task 5: today's steps on an answered day, or done at the target; no refresh). | V (NotificationActionRouterTests, NotificationSchedulerTests) |
| `GoalRepository` | `Services/GoalRepository.swift` | Extension: goals (`GoalDraft`, interview-preparation preset), topics, milestones, goal sessions and week progress, topic study derived from completions, session notes, the fitness goal from the gym schedule (`ensureFitnessGoal`). PLAN-006. | V (GoalRepositoryTests) |
| `BriefingRepository` | `Services/BriefingRepository.swift` | Extension: gathers a morning's briefing inputs from the store (night via `ProposalCoordinator.tonight`, blocks with roles, deadlines, due house tasks, gym split, active goals) and the briefing settings. PLAN-007. | V (BriefingAlarmTests) |

## Coordinators and composers

| Component | Source | Kind | Responsibility | Label |
|---|---|---|---|---|
| `CaptureCoordinator` | `Services/CaptureCoordinator.swift` | struct, created per call | Confirms, updates, removes and shifts timeline items. | V |
| `ProposalCoordinator` | `Services/ProposalCoordinator.swift` | struct | Makes, applies and undoes plan proposals. Reports current pressure. Since PLAN-005: open statuses and an extended in-progress block count as taken time, `tonight(now:)` gives the sleep window, `slotForRemainder` plans the rest of a partly done item. | V (ProposalCoordinatorTests, ReplanningScenarioTests) |
| `NowActions` | `Services/NowActions.swift` | `@MainActor` struct over the store | Extend, pause/resume, done for now, schedule the rest, undo (`NowActionChange`). `NowOffer` is the follow-up Today offers. PLAN-005. | V (NowActionsTests) |
| `GoalCoordinator` | `Services/GoalCoordinator.swift` | `@MainActor` struct over the store | Builds a week plan from real occupancy (blocks, exceptions, constraints, statuses, tonight's sleep), applies it all-or-nothing, undoes it, and picks Today's one offer (`todayOffer`, from `todayRequests`, which the suggested day shares). PLAN-006. | V (GoalCoordinatorTests) |
| `DayPlanCoordinator` | `Services/DayPlanCoordinator.swift` | `@MainActor` struct over the store | The suggested day (PLAN-019 task 7): reads the usual day, sleep window, occupancy, split and goal requests for `DayProposer`; Today's card state (`SuggestedDayCard`); accepts rows as `.routine` blocks in one save (`createTimeBlocks`) and undoes them (`UndoToken.Kind.suggestedDay`); finds Work just past its end for Still working. | V (DayPlanCoordinatorTests) |
| `SuggestionCoordinator` | `Services/SuggestionCoordinator.swift` | struct over the store | Evaluates, accepts, dismisses and undoes suggestions. Learned preferences. | V |
| `ExecutionFactsRepository` | `Services/ExecutionFactsRepository.swift` | Extension: gathers `ExecutionFacts` from blocks, schedule changes, completions, statuses, exceptions, notification events and reminder toggles, once per evaluation. | LocalSwiftDataStore | V |
| `UndoCoordinator` | `Services/UndoCoordinator.swift` | `@Observable` class, owned by RootView | Holds one `UndoToken` and undoes through the coordinators. | V |
| `TodayComposer` | `Services/TodayComposer.swift` | enum/static | Builds `TodaySnapshot` from schedule models. | V |
| `HistoryComposer` | `Services/HistoryComposer.swift` | static | Filters history and builds detail text. | V |
| `StreakMath` | `Services/StreakMath.swift` | static | Recomputes streak and last-completed values from completion events. | V |
| `WorkoutProgression`, `SkincareRotation`, `NutritionMath` | `Services/` | static | Progression and deload, picking the next active, protein and calorie targets. | V |

## Notifications

| Component | Source | Responsibility | Label |
|---|---|---|---|
| `NotificationScheduler` | `Services/NotificationScheduler.swift` | Registers categories. `refreshSoon` merges bursts of calls; `refresh` syncs delivery history, builds planner inputs from the store, and reconciles. Also asks for authorization (once), reports `status`, and schedules snoozes. | V (NotificationSchedulerTests) |
| `NotificationLedger` | `Services/NotificationLedger.swift` | PLAN-008 M3: records `.scheduled` / `.withdrawn` entries during a refresh (idempotent), and infers deliveries the app never saw. The inference is pure. | V (NotificationSchedulerTests, ExecutionIntelligenceTests) |
| `StepCounting` / `MotionStepCounter` | `Services/StepCounter.swift` | The only CoreMotion caller (PLAN-016 task 5): today's steps from `CMPedometer`, nil when unavailable, denied or on error. Read by the notification refresh and Today; nil in unit and UI tests (fake in unit tests). | V (NotificationSchedulerTests, with a fake) |
| `BriefingAlarmScheduler` / `AlarmClient` | `Services/BriefingAlarmScheduler.swift`, `Services/AlarmClient.swift` | The only AlarmKit caller, behind `AlarmClient` (fake in tests). `sync` runs at the end of every notification refresh and never prompts; `requestAuthorization` serializes permission requests. Stop-only alarm. Disabled in unit and UI tests. PLAN-007. PLAN-012 adds the backup alarms (same alarm kind, planned by `BriefingAlarmPlanner`), only while notifications are allowed. | V (BriefingAlarmTests) |
| `NotificationCenterClient` | `Services/NotificationCenterClient.swift` | The slice of `UNUserNotificationCenter` Anchor uses. `SystemNotificationCenter` is the adapter; `AnchorTests/FakeNotificationCenter.swift` is the in-memory fake. Also defines `NotificationAuthorization`, `NotificationStatus` and `DeliveredNotification`. | V |
| `NotificationCenterBridge` | `Services/NotificationCenterBridge.swift` | `UNUserNotificationCenterDelegate`. `handle(actionIdentifier:delivered:now:calendar:userText:)` records the delivery, routes the action (typed text from a text-input action included, PLAN-012), schedules snoozes, sets deep links, then reconciles. | V (NotificationSchedulerTests) |
| `NotificationActionRouter` | `Services/NotificationActionRouter.swift` | Maps an action to its effect: periodic or block completion, skip, start, wind-down acknowledgement, a snooze that keeps metadata, and (PLAN-012) *I'm up*, *10 more minutes* (cap 2) and the three sleep answers; (PLAN-016) walk *Done* / *Skip today* write the day's `WalkDay`, *Later* records `.snoozed`. Records the outcome with the planned time. | V (NotificationActionRouterTests, NotificationSchedulerTests) |
| `WakeCheckUpgrade` | `Services/BriefingUpgrade.swift` | PLAN-012. Once per install (`wakeCheck.upgradeDefaultsApplied`), sets the wake check and sleep question from `briefingAlarmEnabled`. Run from `SeedData` and the refresh. | V (BriefingAlarmTests) |
| `logBedtime(at:)`, `typedBedtime`, `bedtimeDate` | `Services/StatusRepository.swift` | PLAN-012. Log a bedtime for a night that is over, stored like going to bed (`StatusEvent` `asleep`), always ended. `typedBedtime` places a typed clock time on the right night, or nil. `CaptureInterpreter.clockTime(in:)` reads the typed text. | V (StatusRepositoryTests, CaptureInterpreterTests) |
| `BackgroundRefresh` | `Services/BackgroundRefresh.swift` | Submits and runs the `BGAppRefreshTask` (`com.ayushnanda.Anchor.refresh`) that reconciles reminders. | V (code); scheduling by iOS is untested (U) |
| `DeepLinkInbox` | `Services/DeepLinkInbox.swift` | `@Observable` requests from notification actions and intents to `ContentView` (tab, briefing, Today). | V |
| `AnchorContainer` | `Services/AnchorContainer.swift` | PLAN-018. The one `ModelContainer` and `DeepLinkInbox` per process, shared by the app, background refresh and intents. | V |
| Intents | `Intents/AnchorIntents.swift`, `Intents/ShortcutActions.swift` | PLAN-018. Four App Intents and the `AppShortcutsProvider`; `ShortcutActions` holds the testable writes. | V (ShortcutActionsTests) |
| `WidgetSnapshotWriter` | `Services/WidgetSnapshotWriter.swift` | PLAN-018 (ADR-002). Builds `WidgetSnapshot` from `todaySnapshot`, the status and goal progress; writes it to the app group and reloads widgets only when the content changed. Runs at the end of every refresh. | V (WidgetSnapshotTests) |
| `LiveActivityController` | `Services/LiveActivityController.swift` | PLAN-018. `sync(store:)` starts, updates or ends the one Live Activity for the block in Now; the rule is the pure `LiveActivityDecision.decide`. Runs at the end of every refresh, after the snapshot writer. Remembers the last started block (`liveActivity.startedBlockID`). | V (LiveActivityTests) |
| `AnchorWidgets` (target) | `../AnchorWidgets/` | PLAN-018. Widget extension: widgets and the Live Activity UI (`NowLiveActivity`). Reads only the snapshot file and the activity's state; never opens the store (ADR-002). Compiled with `ANCHOR_WIDGET_EXTENSION`. | V |
| `Shared` | `../Shared/` | PLAN-018. Compiled into the app and the extension: `WidgetSnapshot`, `NowActivityAttributes`, and the Live Activity intents (`CompleteNowBlockIntent`, `ExtendNowBlockIntent`), whose bodies run only in the app. Foundation, ActivityKit and AppIntents only. | V |

## Views (by tab, PLAN-004)

| Area | Files | Data access | Label |
|---|---|---|---|
| Shell | `ContentView.swift` (`AppTab`, `PlanRoute`, `PlanRouteDestination`), `RootView.swift`, `StoreUnavailableView.swift` | DeepLinkInbox, capture presentation | V |
| Today | `TodayView.swift` (+ `TodayBottomBar`), `SmartTodayList.swift` (+ `Today/WalkTodayRow.swift`, PLAN-016), `Components/*`, `Capture/*`; snapshot logic in `Domain/TodaySnapshot.swift` (`TodayGlance`, `TodayFormat`) | `@Query`, store, UndoCoordinator, capture presentation. Also calls `modelContext.save()` directly for late-night mode. | V |
| Plan | `Plan/PlanHomeView.swift` → Workout (`Workout/WorkoutView.swift`, `ExerciseLogCard.swift`, `ExerciseHistoryView.swift`, `Components/CompactGymLogger.swift`; at home `Workout/WorkoutLogSheet.swift`'s `WorkoutLogForm`, also presented from Today), `NutritionView.swift`, `SkincareView.swift`, House tasks (`TasksView.swift`, `PeriodicTaskRow.swift`) | `@Query` plus store | V |
| Goals (PLAN-006) | `Goals/GoalsHomeView.swift` (`GoalRoute`) → `GoalDetailView.swift`, `GoalEditorView.swift`, `GoalWeekPlanSheet.swift`; `GoalFormat.swift`; `SessionNoteSheet.swift` (from Today) | store and `GoalCoordinator`; `@Query` only to observe changes | V |
| Progress | `Progress/ProgressHomeView.swift` → `HistoryView.swift` (goals section `Goals/GoalsProgressSection.swift` and `WalksProgressSection` (in `ProgressHomeView.swift`, PLAN-016) when `showsGoals`, glance, weight detail sheet with a Chart, heatmap, history) → `InsightsView.swift`; weight math in `Domain/WeightTrend.swift` | store; `@Query` for weigh-ins in History and for Insights | V |
| Status (PLAN-005) | `StatusSheet.swift` (`StatusLine`, `StatusSheet`) | values and callbacks from `TodayView` | V |
| Settings | `SettingsView.swift`, `NotificationSettingsView.swift`, `SleepSettingsView.swift`, `ChecklistSettingsView.swift` (PLAN-019: checklist items on/off, rename, add and delete your own) | `@Query`, modelContext, store | V |
| Onboarding | `OnboardingView.swift` (age and sex, then the alarm offer step) | none; sends results back through a callback | V |
| Morning briefing (PLAN-007) | `Briefing/MorningBriefingViews.swift` (`MorningBriefingSection`, `MorningBriefingDetail`, `BriefingAlarmOfferStep`, `BriefingAlarmOfferCopy`; PLAN-012 adds `SleepQuestionSheet` and the sleep question row in the Morning section; `SleepSettingsView` gains the wake check and sleep question settings, `NotificationSettingsView` the follow-up switch) | values and callbacks from `TodayView` and `OnboardingView` | V |
| Debug only | `Debug/ComponentGallery.swift` (Settings → Design gallery, or `-anchor-gallery <page>`) | none | V |

`TaskCard` (and `ChecklistIcon`) were removed in PLAN-004 step 6. Checklist and house-task rows use `AnchorCheckRow`.

## Theme and utilities

| Component | Source | Responsibility | Label |
|---|---|---|---|
| `AnchorColor`, `AnchorRadius`, `AnchorSpacing`, `AnchorMotion` | `Theme/AnchorColor.swift` | Light and dark tokens. Motion respects Reduce Motion. | V |
| `AnchorFont` | `Theme/AnchorFont.swift` | Lato that scales with Dynamic Type (`relativeTo:`). Falls back to the system font. | V |
| `AnchorChrome` / `AnchorTheme` | `Theme/AnchorChrome.swift` | Hairlines, fields, compact actions, view modifiers (`anchorTabRoot`, `anchorSegmentedPicker`), UIKit appearance. | V |
| `AnchorComponents` | `Theme/AnchorComponents.swift` | The editorial kit: buttons, section headers, rows, time blocks, Now, notices, metrics, detail sheet, empty state, page header, forms. See `docs/design-system.md`. | V |
| `LaunchMode` | `Utilities/LaunchMode.swift` | `isUITesting`: true only in DEBUG builds launched with `-ui-testing`. `seedsCurrentBlock`: also needs `-ui-testing-current-block`. `seedsGoalSession`: also needs `-ui-testing-goal-session` (PLAN-006). | V |
| `UITestFixtures` | `Utilities/UITestFixtures.swift` | DEBUG only. Adds a "Focus block" in progress, or an interview-preparation goal with a mock interview in progress (PLAN-006), to the in-memory UI-test store (precondition: `isUITesting`). | V |
| `Calendar+Day`, `GymDay`, `TodayGrouping`/`DayPeriod` | `Utilities/` | Day helpers, weekday → split, grouping by morning, day and evening. | V |
| `DayScopedFlag` | `Utilities/DayScopedFlag.swift` | Legacy day-scoped UserDefaults flags. Only read by the backfill now. | V |
| `PreviewContainer`, `Haptics` | `Utilities/` | In-memory preview data and haptic feedback. | V |
