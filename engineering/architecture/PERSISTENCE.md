# Persistence and SwiftData

**Status:** Verified baseline. Last verified 2026-12-06 at commit `8da4ee3`. Updated by PLAN-002 (Phase 0) on branch `phase-0-safety-net`, and for schema V2 by PLAN-005 (Phase 3) on `phase-3-status-sleep`, and for schema V3 by PLAN-006 (Phase 4) on `phase-4-goals`, and for schema V4 by PLAN-007 (Phase 5a) on `phase-5a-briefing`, and for schema V6 by PLAN-012 on `plan-012-follow-ups` (verified 2026-12-11 at commit `2e40388`, not merged), and for schema V8 by PLAN-019 task 1 (2026-12-11).
Labels: V = Verified · D = Documented · P = Proposed · U = Unknown.

## Container (V)

- **Created once per process** in `Services/AnchorContainer.swift` (`AnchorContainer.shared`, PLAN-018 step 8) through `AnchorStoreOpener.open` (`Models/AnchorSchema.swift`, PLAN-005). `AnchorApp`, `BackgroundRefresh` and the Shortcuts intents all use this one container, so the store is never opened twice in one process. A failure is kept as the result, not retried. In UI-testing launches it is in memory only. It opens `ModelContainer(for: AnchorSchema.make(), migrationPlan: AnchorMigrationPlan.self, ...)`.
  - If that fails, it opens the store once through `AnchorV1BridgePlan` (V1 only, no stages), exactly as Phase 0–2 builds did, then retries the full plan. This is for pre-versioning stores whose shape matches no version (the first build had 20 models). If both fail, it throws the original error. It never deletes or resets anything.
  - It sets no URL or `cloudKitDatabase`, so the store goes in the default SwiftData location. `groupContainer` is set to `.none` explicitly (`AnchorContainer.configuration`, PLAN-018 step 11, ADR-002), so the app-group entitlement the widgets need can never move the store; `WidgetSnapshotTests` checks it.
- **If container creation fails,** the app logs the error (`AnchorLog`) and shows `StoreUnavailableView`, which says nothing was deleted and shows the error domain and code. It never deletes or resets the store (ADR-001). Before PLAN-002 this was a `fatalError`.
- **Injected with** `.modelContainer(...)`. `mainContext` is also given to `NotificationCenterBridge`.
- **Previews:** in memory, set up in `Utilities/PreviewContainer.swift`.
- **Tests:** in memory, using `ModelConfiguration(isStoredInMemoryOnly: true)`.

## Schema and migration (V)

- **Schema (ADR-001, Accepted):** `Models/AnchorSchema.swift`.
  - `AnchorSchema.make()` returns `Schema(versionedSchema: AnchorSchema.Current.self)`, and `Current = AnchorSchemaV8` (PLAN-019).
  - `AnchorSchemaV1` (1.0.0) is **frozen**: its 27 models are nested copies in `Models/AnchorSchemaV1.swift`, taken at `9ef35f3`. Don't edit them.
  - `AnchorSchemaV2` (2.0.0) is **frozen** as nested copies in `Models/AnchorSchemaV2.swift`, taken at `825dbb3` (29 models). It added `StatusEvent` and `SleepSchedule`, plus `NotificationPreferences.blockRemindersEnabled` (default `true`).
  - `AnchorSchemaV3` (3.0.0) is **frozen** as nested copies in `Models/AnchorSchemaV3.swift`, taken at `68ca09d` (32 models). It added `Goal`, `GoalTopic` and `GoalMilestone` (Goal.swift), the optional `TimeBlock.goalID`, `goalTopicID` and `goalSessionKindRaw`, and the optional `ActivityCompletionEvent.note`.
  - `AnchorSchemaV4` (4.0.0) is **frozen** as nested copies in `Models/AnchorSchemaV4.swift`, taken at `8d45100` (32 models). It added four defaulted fields to `NotificationPreferences` for the morning briefing: `briefingEnabled` (true), `briefingOffsetMinutes` (0), `briefingAlarmEnabled` (true) and `briefingAlarmCardAnswered` (false).
  - `AnchorSchemaV5` (5.0.0) is frozen (nested copies in `AnchorSchemaV5.swift`). It adds four defaulted fields to `SuggestionPreferences` for the execution-intelligence patterns (PLAN-008): `sessionOverrunEnabled`, `timeOfDayFitEnabled`, `workoutAfterLateWorkEnabled` and `ignoredRemindersEnabled`, all `true`.
  - `AnchorSchemaV6` (6.0.0) is frozen (nested copies in `AnchorSchemaV6.swift`, taken at `a046e15`, 32 models). It added four defaulted fields to `NotificationPreferences` (PLAN-012): `wakeCheckEnabled` (true), `wakeCheckDelayMinutes` (10), `sleepQuestionEnabled` (true) and `followUpEnabled` (true). `WakeCheckUpgrade` (BriefingUpgrade.swift) runs once per install and sets the first and third to `briefingAlarmEnabled`.
  - `AnchorSchemaV7` (7.0.0) is frozen (nested copies in `AnchorSchemaV7.swift`, taken at `6d1401d`, 33 models; PLAN-016). It added the `WalkDay` model (`date` start of day, `statusRaw` done/skipped, optional `stepCount`), `Exercise.placeRaw` and `UserProfile.trainingPlaceRaw` (both default `"gym"`, enum `TrainingPlace`), and seven defaulted `NotificationPreferences` fields: `walkEnabled` (true), `walkStepTarget` (8000), `walkFirstHour`/`walkFirstMinute` (13:30), `walkSecondHour`/`walkSecondMinute` (18:30) and `stepCountEnabled` (false). `Exercise.place` and `UserProfile.trainingPlace` are read since PLAN-016 task 3 (every exercise list filters by the profile's place); the walk fields are read since task 4, `stepCountEnabled` and `WalkDay.stepCount` since task 5: `stepCount` holds only today's pedometer total, written on a day already answered or when the target is reached (DATA_FLOWS flow 18 step 6).
  - `AnchorSchemaV8` (8.0.0) lists the 34 live top-level types (PLAN-019). It adds the `UsualDay` model (`weekday` 1 = Sunday … 7 = Saturday, `isWorkDay`, `workStartMinute`/`workEndMinute`, `lunchMinute`, `dinnerMinute` in minutes after midnight, and `includesWorkout`, `includesGoalSessions`, `includesWindDown`) and `DailyChecklistItem.isActive` (default true). `UsualDay.ensure(in:)` inserts the seven `UsualDay.defaults()` (Monday–Friday work 10:00–19:00, weekend off, lunch 13:30, dinner 20:30, all routines on) only when no live row exists; Settings → My usual day calls it when it first opens, never at launch (PLAN-019 task 7). `DayPlanCoordinator` reads the rows to suggest the day; accepted rows are ordinary `TimeBlock`s with `provenance` `.routine` (work and meals as commitments with an activity each, the workout as the Fitness goal's session or an exercise commitment, goal sessions as goal tasks). No schema change.
  - `AnchorMigrationPlan` has `schemas: [V1 … V8]` and seven stages, `v1ToV2` through `v7ToV8`, all `.lightweight`.
  - New `ObservationKind` and `LearnedPreferenceKey` raw values (PLAN-008) are stored as strings in `RoutineSuggestionRecord` and `LearnedPreference`; no stage is needed. An older build would read them as the gym kind, but no older build opens a V5 store (below). What an accepted pattern changed (a goal's `sessionMinutes` or `preferredTime`, or one reminder toggle) and its old value go in the existing `rollbackJSON` (`PreferenceRollback`, new optional fields).
  - **V1 bridge guard (PLAN-006):** `AnchorStoreOpener.mayUseV1Bridge(storeURL:)` reads the store's metadata and allows the bridge only when every entity in it is a V1 entity. Any other open failure throws, and the app shows `StoreUnavailableView`. Without the guard, a failing V2 or V3 store would have been bridged down to V1's shape, dropping statuses, the sleep schedule and goals.
- **Every schema change** needs a new version, a fixture from the previous version and a migration test (ADR-001).
- **Fixtures** in `AnchorTests/Fixtures/`:
  - `AnchorStore-v0.store`: written by the pre-versioning schema at `8da4ee3`.
  - `AnchorStore-v0-init.store`: from the first build (`92a465f`, 20 models).
  - `AnchorStore-v1.store`: written by V1 before any model changed for V2.
  - `AnchorStore-v2.store`: written by V2 at `825dbb3`, before any model changed for V3.
  - `AnchorStore-v3.store`: written by V3 at `68ca09d`, before any model changed for V4.
  - `AnchorStore-v4.store`: written by V4 at `8d45100`, before any model changed for V5, with a non-default briefing offset and the alarm card answered.
  - `AnchorStore-v5.store`: written by V5 at `a40c058`, before any model changed for V6 (default values).
  - `AnchorStore-v6.store`: written by V6 at `a046e15`, before any model changed for V7 (default values).
  - `AnchorStore-v7.store`: written by V7 at `6d1401d`, before any model changed for V8 (default values; 25 gym and 20 home exercises).
- **`SchemaMigrationTests`** (22, counted in source) prove:
  - v0, v0-init, V1, V2, V3, V4, V5, V6 and V7 stores open as V8 with their records and the UUID links intact, and get the briefing, pattern, PLAN-012 and PLAN-016 defaults (wake check, sleep question and follow-up on, delay 10); V4's own settings are kept (`testEveryOlderFixtureOpensAsCurrent`, `testV2StoreMigratesToV3`, `testV3StoreMigratesToV4`, `testV4StoreMigratesToV5`, `testV5StoreMigratesToV6`, which also keeps V5's pattern switches and the `WorkoutSession`/`SetLog` relationship, and checks that a changed value survives a reopen).
  - Only stores holding nothing but V1 entities may use the bridge (`testOnlyPreV2StoresMayUseTheV1Bridge`).
  - The init-commit store opens through the bridge.
  - A migrated store reopens and accepts writes.
- **Rollback:** a Phase 0–2 build (V1-only plan) still opens a store that V2 has opened, and keeps every V1 record. Records only V2 knows about (statuses, the sleep schedule) don't survive that round trip (`testRollbackToV1BuildKeepsV1RecordsAndDropsV2OnlyRecords`).
- **Rollback from V3 to a Phase 3 build:** that build has no bridge guard. It fails to open a V3 store through its V1+V2 plan and then bridges it down to V1, so V2 and V3 records (statuses, the sleep schedule, goals) are lost (`testRollbackToPhase3BuildAfterV3`). Back up before the first V3 launch.
- **Rollback from V4 to a Phase 4 build:** that build has the bridge guard. Its V1–V3 plan can't open a V4 store and the guard keeps the store off the bridge, so it shows the error screen and nothing is lost; the store opens again under V4 with everything in it (`testRollbackToPhase4BuildAfterV4`).
- **Rollback from V5 to a Phase 5a build:** the same protection. Its V1–V4 plan can't open a V5 store, so it shows the error screen and nothing is lost (`testRollbackToPhase5aBuildAfterV5`).
- **V7 (PLAN-016):** every fixture opens as V7 with exercises and the profile on gym, the walk defaults and no walk days (`testEveryOlderFixtureOpensAsCurrent`, `testV6StoreMigratesToV7`). Rollback to a V6 build is expected to show the error screen with nothing lost, as for V6; not tested.
- **V8 (PLAN-019):** every fixture opens as V8 with every checklist item active and no usual days (`testEveryOlderFixtureOpensAsCurrent`, `testV7StoreMigratesToV8`, which also checks that a turned-off item and the seven ensured usual days survive a reopen). `testUsualDayDefaults` and `testUsualDayEnsureIsIdempotent` cover the defaults. Rollback to a V7 build is expected to show the error screen with nothing lost, as for V7; not tested.
- **Rollback from V6 to a PLAN-008 build (expected, not tested):** by the same reasoning its V1–V5 plan can't open a V6 store, so it should show the error screen with nothing lost. No test covers it (there is none like `testRollbackToPhase5aBuildAfterV5` for V6).
- **Draft schemas on a development simulator:** a store opened by an uncommitted draft of a version has a model hash no committed version knows. It fails with "Cannot use staged migration with an unknown model version", the guard keeps it off the bridge, and the app shows the error screen with the store untouched. This happened to the development simulator during PLAN-006 (see the plan's progress log). Devices only ever get committed versions.
- **Entity names:** the bare class names, for example `UserProfile` and `WorkoutSession`, as seen in the fixture's `Z_PRIMARYKEY` table.
- **Sign of an earlier migration:** the comment in `SeedData.swift:35` says SwiftData "applies one default UUID to every migrated row".
  - `uniquifyAllRecordIDs` (`SeedData.swift:36-58`) repairs that on every launch for 21 model types.
  - It does not repair the 6 schedule models: Activity, PlanTask, TimeBlock, ScheduleConstraint, ScheduleChangeEvent, DayException.

## Conventions (V)

1. **Shared record fields.** Every model conforms to `SyncableRecord` (`Models/SyncableRecord.swift`) and has `id: UUID`, `createdAt`, `updatedAt`, `isDeleted: Bool` and `syncStatusRaw: String`.
   - `markDirty()` and `markDeleted()` update those fields.
   - No sync exists. The fields are only placeholders for it.
2. **Soft delete only.** Nothing in the source calls `context.delete`. Records are flagged with `markDeleted()` (`isDeleted = true`, `.pendingDelete`).
   - Queries and filters exclude them by hand, using `!isDeleted` or `syncStatus != .pendingDelete`.
3. **Links between records are UUID fields, not relationships.** Examples: `checklistItemID`, `periodicTaskID`, `timeBlockID`, `routineStepID`.
   - The only `@Relationship` is `WorkoutSession.setLogs` → `SetLog.session`, with delete rule `.cascade` (`Models/WorkoutSession.swift:10-11`).
4. **Enums are stored as `*Raw: String`.** Computed wrappers convert them, and unknown raw values fall back to a default (e.g. `TaskCategory(rawValue:) ?? .gym`).
5. **No uniqueness constraints.** There is no `@Attribute(.unique)`, and nothing uses `@Transient`.
   - Duplicate completions are prevented in code through `idempotencyKey` (`CompletionIdempotency.key(kind:recordID:day:calendar:)`) and same-day checks.
6. **Completion state is event-sourced.** Completion events are the source of truth.
   - `lastCompletedDate` and `streakCount` on `DailyChecklistItem` and `PeriodicTask` are caches. `StreakMath.recompute` rebuilds them after each write or undo.
7. **Saves are explicit and logged.** Writes call `ModelContext.saveLogged(_:)` (`Utilities/AnchorLog.swift`), either directly or through `LocalSwiftDataStore.save()` / `saveScheduleChanges()`, which pass along the caller's function name.
   - A failure is logged on the device (operation, error domain and code public; description private) and the call returns `false`.
   - Callers still carry on as before. There are no user-facing save errors yet.
   - Whether the code also relies on autosave is **U**.

## Model inventory (V)

All of these live in `Anchor/Models/`. In the table, "events" are records that only get appended to.

| Group | Model (file) | Notes |
|---|---|---|
| Profile | `UserProfile` (UserProfile.swift) | Weight, height, age, sex, activity multiplier, current mode, late-night flag and date |
| Profile | `WeightEntry` (WeightEntry.swift) | Date and kg |
| Workout | `Exercise`, `GymScheduleDay` | Seeded. Each `GymScheduleDay` maps a weekday to a split day. |
| Workout | `WorkoutSession` ⇄ `SetLog` | The only relationship, with cascade delete |
| Checklist | `DailyChecklistItem`, `ChecklistCompletionEvent` (CompletionEvents.swift) | Item, plus completion events linked by `checklistItemID`. Since V8 the item has `isActive` (default true). |
| Periodic | `PeriodicTask`, `PeriodicTaskCompletionEvent` | `cadenceDays`, `activeInModesRaw`, `pausesDuringAway`, `reminderKey` |
| Skincare / routines | `SkincareNightLog`, `RoutineStep`, `RoutineCompletionEvent` (RoutineEvents.swift) | Steps come from `RoutineCatalog` (6 steps) |
| Schedule | `Activity`, `PlanTask`, `TimeBlock`, `ScheduleConstraint`, `ScheduleChangeEvent` (ScheduleModels.swift), `DayException` | Links are UUIDs (`activityID`, `planTaskID`, `timeBlockID`) |
| Activity history | `ActivityCompletionEvent` (ActivityEvents.swift) | Planned vs actual activity, corrections |
| Notifications | `NotificationPreferences`, `NotificationEvent`, `ActionEvent` (NotificationOutcomes.swift) | One preferences row is ensured at launch. Outcomes go into the two event models. Since V4 the preferences row also holds the morning briefing and wake-alarm settings (PLAN-007). Scheduled alarms live in AlarmKit, not the store; they are rebuilt from the plan on every refresh. Since PLAN-008 M3, `NotificationEvent` also holds a ledger (`outcomeRaw` `scheduled` / `withdrawn`, no schema change) and in-app briefing opens (`requestIdentifier` `inApp.briefing`). An unknown `outcomeRaw` reads as `.delivered`, so a build without these values would miscount them; none can open a V5 store. Since V6 the row also holds `wakeCheckEnabled`, `wakeCheckDelayMinutes`, `sleepQuestionEnabled` and `followUpEnabled` (PLAN-012). New `NotificationKind` values `wakeCheck` and `sleepCheck` are stored as strings in `NotificationEvent` (no stage). The wake check's answers are ledger rows: `.completed` is "I'm up", `.snoozed` is "10 more minutes". A bedtime answered in the morning is a `StatusEvent` of kind `asleep`, as for going to bed. |
| Suggestions | `RoutineSuggestionRecord`, `SuggestionResponseEvent`, `LearnedPreference`, `SuggestionPreferences` (SuggestionModels.swift) | `rollbackJSON` stored for reversibility |
| Status (V2) | `StatusEvent` (StatusEvent.swift) | Kind, custom title, `startedAt`, optional `expectedEndAt` and `endedAt`, optional `timeBlockID`. Open when `endedAt == nil`; at most one is open. |
| Sleep (V2) | `SleepSchedule` (SleepSchedule.swift) | One live row: bedtime, wake, minimum sleep, wind-down, max late shift. `plan` gives the pure `SleepPlan`. |
| Goals (V3) | `Goal`, `GoalTopic`, `GoalMilestone` (Goal.swift) | A goal has a kind, weekly target (sessions × minutes), preferred time, optional start minute, fixed weekdays, optional target date, its own `Activity` (`activityID`), pause and Today-offer flags, and an optional `seedKey` (the fitness goal). Topics and milestones link by `goalID`. When a topic was studied is derived from completed sessions, not stored. |
| Usual day (V8) | `UsualDay` (UsualDay.swift) | One row per weekday: work day or not, work hours, lunch and dinner times, and which routines a proposed day includes. Seven defaults via `UsualDay.ensure(in:)`. |
| Goal sessions (V3) | `TimeBlock.goalID`, `goalTopicID`, `goalSessionKindRaw`; `ActivityCompletionEvent.note` | A goal session is a `.task` block owned by the goal's activity, with no plan task. The note holds what you wrote after a mock interview. |

The full list of fields with their types and defaults is in the source. This table is kept short on purpose so it does not drift out of date.

## Write sites (V)

| Writer | Models written |
|---|---|
| `LocalSwiftDataStore` | ChecklistCompletionEvent, PeriodicTaskCompletionEvent, NotificationEvent, ActionEvent, WeightEntry, SkincareNightLog, WorkoutSession, SetLog, UserProfile (weight); `persist(_:)` for any model |
| `ScheduleRepository` ext. | Activity, PlanTask, TimeBlock, ScheduleConstraint, DayException, ScheduleChangeEvent |
| `RoutineRepository` ext. | RoutineStep, RoutineCompletionEvent |
| `ActivityEventRepository` ext. | ActivityCompletionEvent, ScheduleChangeEvent |
| `SuggestionCoordinator` | SuggestionPreferences, RoutineSuggestionRecord, LearnedPreference, SuggestionResponseEvent |
| `StatusRepository` ext. (PLAN-005) | StatusEvent; ActivityCompletionEvent when Exercising is set against an exercise block |
| `NowActions` (PLAN-005) | TimeBlock (extend, done for now, a new block for the rest), ActivityCompletionEvent, StatusEvent (pause/resume), ScheduleChangeEvent (via `updateTimeBlock`) |
| `SleepSettingsView` | SleepSchedule (through `store.persist`) |
| `GoalRepository` ext. (PLAN-006) | Goal, GoalTopic, GoalMilestone, Activity (the goal's own), TimeBlock (soft-deletes future sessions when a goal is deleted), ActivityCompletionEvent (`note`) |
| `GoalCoordinator` (PLAN-006) | TimeBlock (accepted sessions, through `createTimeBlock`; undo soft-deletes them) |
| `NotificationScheduler` | NotificationPreferences (ensures the row exists, backfills `reminderKey`) |
| `SeedData` | Exercise, GymScheduleDay, PeriodicTask, DailyChecklistItem, preference rows, backfilled events |
| Views (direct) | `RootView.createProfile` (UserProfile insert); `TodayView`/`TodayBottomBar` (late-night flag, then `modelContext.save()`) |

## Seed and per-launch backfill (V)

`SeedData.seedIfNeeded` runs from `RootView.onAppear` and after onboarding. Its errors are ignored with `try?`.

- **First launch** is detected when `Exercise` has a count of 0. The seed then inserts:
  - 25 gym Exercises
  - 7 GymScheduleDays
  - 3 PeriodicTasks
  - 10 DailyChecklistItems
- **Home program (PLAN-016, retired by PLAN-019 task 6):** stores that ran PLAN-016 keep its 20 home `Exercise` rows; nothing deletes them and they show only once logged. No home exercises are seeded any more; home exercises are created when you log a new name (`logHomeWorkout`, split `.rest`).
- **Every launch** it:
  - ensures the `NotificationPreferences` and `SuggestionPreferences` rows exist
  - runs `backfillPhase5`, which makes record IDs unique and creates completion events from legacy `lastCompletedDate` values
  - runs `ensureRoutineCatalog`
  - runs `backfillRoutineCompletions`
  - runs `ensureSleepSchedule` (PLAN-005): creates the one `SleepSchedule` if none exists, taking bedtime from `NotificationPreferences.bedtimeHour/Minute`. After that, the preference's bedtime fields are no longer read (TD-016).
  - runs `ensureFitnessGoal` (PLAN-006, P4-F): creates the Fitness goal once (`seedKey`) from the gym schedule's training weekdays and `gymHour`, and keeps its weekdays in step. A deleted fitness goal is not recreated. Settings calls it again when the gym split changes.
- The onboarding gate is separate. It checks whether a non-deleted `UserProfile` exists, and seeding never creates a profile.

## Non-SwiftData state (V)

- **UserDefaults:** only `DayScopedFlag` keys (`anchor.dayflag.<key>.<startOfDay epoch>`).
  - These are legacy. Their only remaining reader is `RoutineRepository.backfillRoutineCompletions`, and nothing clears them.
- **`@AppStorage("goalOffer.dismissed")`** (PLAN-006, `TodayView`): the goals whose Today offer you dismissed with "Not now", as `yyyy-MM-dd|uuid,uuid`. Only entries for today count, so it resets itself the next day. It holds goal IDs only, stays on the device, and losing it only brings an offer back.
- **`@AppStorage("briefing.doneDay")`** (PLAN-007, `TodayView`): the day (`yyyy-MM-dd`) you tapped Done on the Morning section; it hides the section until the next day. UI tests keep it in memory instead.
- **`briefing.upgradeDefaultsApplied`** (PLAN-007, `Services/BriefingUpgrade.swift`, standard `UserDefaults`): set the first time a V4 build runs with a preferences row. On that run, if every other reminder type (gym, movement, bedtime, periodic tasks, planned blocks) was off, the briefing and its alarm are turned off and the alarm card counts as answered. Never written in unit or UI tests. Losing it re-runs the check once, which only acts if everything is still off.
- **`wakeCheck.upgradeDefaultsApplied`** (PLAN-012, `WakeCheckUpgrade` in `Services/BriefingUpgrade.swift`, standard `UserDefaults`): set the first time a V6 build runs with a preferences row. On that run the wake check and sleep question are set to the alarm setting (`briefingAlarmEnabled`). Losing it re-runs that once, which would overwrite a later change of those two switches.
- **Not used:** `@SceneStorage`, Keychain, and direct file I/O.
- **Pending notification requests:** state managed by the OS, not app data.

## Migration risks (V facts → risk assessment)

| Risk | Basis | Severity |
|---|---|---|
| A future schema change that lightweight migration can't infer, if it is shipped without a custom stage and a fixture test, would make the store fail to open. The app would show `StoreUnavailableView` and would not crash. | ADR-001 process now required | Medium (was High before PLAN-002) |
| Duplicate UUIDs in the 6 schedule models would not be repaired. | `uniquifyAllRecordIDs` scope | Medium (U whether it happens) |
| Save failures are logged but invisible to the user. | `saveLogged` | Low to medium |
| UUID links have no referential integrity. Orphaned events are possible. | Convention 3 | Low to medium. This is mitigated by soft delete. |

## Change protocol

Any change to the persisted schema needs an impact analysis before implementation (see `.claude/rules/swiftdata.md`, skill `impact-analysis`). The analysis must cover:
- existing local stores and installed app versions
- optionality and default values for new properties
- a new schema version under `AnchorMigrationPlan`: freeze V1 first, then decide between lightweight and custom stages (ADR-001)
- relationship and delete-rule compatibility, and the soft-delete convention
- data preservation and rollback limits
- tests using representative pre-change data

Never reset the user's store to make a schema change look successful.
