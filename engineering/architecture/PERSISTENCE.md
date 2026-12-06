# Persistence and SwiftData

**Status:** Verified baseline. Last verified 2026-12-06 at commit `8da4ee3`. Updated by PLAN-002 (Phase 0) on branch `phase-0-safety-net`, and for schema V2 by PLAN-005 (Phase 3) on `phase-3-status-sleep`.
Labels: V = Verified · D = Documented · P = Proposed · U = Unknown.

## Container (V)

- **Created in** `Anchor/AnchorApp.swift` through `AnchorStoreOpener.open` (`Models/AnchorSchema.swift`, PLAN-005). It opens `ModelContainer(for: AnchorSchema.make(), migrationPlan: AnchorMigrationPlan.self, ...)`.
  - If that fails, it opens the store once through `AnchorV1BridgePlan` (V1 only, no stages), exactly as Phase 0–2 builds did, then retries the full plan. This is for pre-versioning stores whose shape matches no version (the first build had 20 models). If both fail, it throws the original error. It never deletes or resets anything.
  - It sets no URL, `cloudKitDatabase` or `groupContainer`, so the store goes in the default SwiftData location.
- **If container creation fails,** the app logs the error (`AnchorLog`) and shows `StoreUnavailableView`, which says nothing was deleted and shows the error domain and code. It never deletes or resets the store (ADR-001). Before PLAN-002 this was a `fatalError`.
- **Injected with** `.modelContainer(...)`. `mainContext` is also given to `NotificationCenterBridge`.
- **Previews:** in memory, set up in `Utilities/PreviewContainer.swift`.
- **Tests:** in memory, using `ModelConfiguration(isStoredInMemoryOnly: true)`.

## Schema and migration (V)

- **Schema (ADR-001, Accepted):** `Models/AnchorSchema.swift`.
  - `AnchorSchema.make()` returns `Schema(versionedSchema: AnchorSchema.Current.self)`, and `Current = AnchorSchemaV2` (PLAN-005).
  - `AnchorSchemaV1` (1.0.0) is **frozen**: its 27 models are nested copies in `Models/AnchorSchemaV1.swift`, taken at `9ef35f3`. Don't edit them.
  - `AnchorSchemaV2` (2.0.0) lists the 29 live top-level types. It adds `StatusEvent` and `SleepSchedule`, plus `NotificationPreferences.blockRemindersEnabled` (default `true`).
  - `AnchorMigrationPlan` has `schemas: [V1, V2]` and one stage, `v1ToV2 = .lightweight`.
- **Every schema change** needs a new version, a fixture from the previous version and a migration test (ADR-001).
- **Fixtures** in `AnchorTests/Fixtures/`:
  - `AnchorStore-v0.store`: written by the pre-versioning schema at `8da4ee3`.
  - `AnchorStore-v0-init.store`: from the first build (`92a465f`, 20 models).
  - `AnchorStore-v1.store`: written by V1 before any model changed for V2.
- **`SchemaMigrationTests`** (7) prove:
  - v0 and V1 stores open as V2 with their records, the `WorkoutSession`/`SetLog` relationship and the UUID links intact.
  - The init-commit store opens through the bridge.
  - A migrated store reopens and accepts writes.
- **Rollback:** a Phase 0–2 build (V1-only plan) still opens a store that V2 has opened, and keeps every V1 record. Records only V2 knows about (statuses, the sleep schedule) don't survive that round trip (`testRollbackToV1BuildKeepsV1RecordsAndDropsV2OnlyRecords`).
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
| Checklist | `DailyChecklistItem`, `ChecklistCompletionEvent` (CompletionEvents.swift) | Item, plus completion events linked by `checklistItemID` |
| Periodic | `PeriodicTask`, `PeriodicTaskCompletionEvent` | `cadenceDays`, `activeInModesRaw`, `pausesDuringAway`, `reminderKey` |
| Skincare / routines | `SkincareNightLog`, `RoutineStep`, `RoutineCompletionEvent` (RoutineEvents.swift) | Steps come from `RoutineCatalog` (6 steps) |
| Schedule | `Activity`, `PlanTask`, `TimeBlock`, `ScheduleConstraint`, `ScheduleChangeEvent` (ScheduleModels.swift), `DayException` | Links are UUIDs (`activityID`, `planTaskID`, `timeBlockID`) |
| Activity history | `ActivityCompletionEvent` (ActivityEvents.swift) | Planned vs actual activity, corrections |
| Notifications | `NotificationPreferences`, `NotificationEvent`, `ActionEvent` (NotificationOutcomes.swift) | One preferences row is ensured at launch. Outcomes go into the two event models. |
| Suggestions | `RoutineSuggestionRecord`, `SuggestionResponseEvent`, `LearnedPreference`, `SuggestionPreferences` (SuggestionModels.swift) | `rollbackJSON` stored for reversibility |
| Status (V2) | `StatusEvent` (StatusEvent.swift) | Kind, custom title, `startedAt`, optional `expectedEndAt` and `endedAt`, optional `timeBlockID`. Open when `endedAt == nil`; at most one is open. |
| Sleep (V2) | `SleepSchedule` (SleepSchedule.swift) | One live row: bedtime, wake, minimum sleep, wind-down, max late shift. `plan` gives the pure `SleepPlan`. |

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
| `NotificationScheduler` | NotificationPreferences (ensures the row exists, backfills `reminderKey`) |
| `SeedData` | Exercise, GymScheduleDay, PeriodicTask, DailyChecklistItem, preference rows, backfilled events |
| Views (direct) | `RootView.createProfile` (UserProfile insert); `TodayView`/`TodayBottomBar` (late-night flag, then `modelContext.save()`) |

## Seed and per-launch backfill (V)

`SeedData.seedIfNeeded` runs from `RootView.onAppear` and after onboarding. Its errors are ignored with `try?`.

- **First launch** is detected when `Exercise` has a count of 0. The seed then inserts:
  - 25 Exercises
  - 7 GymScheduleDays
  - 3 PeriodicTasks
  - 10 DailyChecklistItems
- **Every launch** it:
  - ensures the `NotificationPreferences` and `SuggestionPreferences` rows exist
  - runs `backfillPhase5`, which makes record IDs unique and creates completion events from legacy `lastCompletedDate` values
  - runs `ensureRoutineCatalog`
  - runs `backfillRoutineCompletions`
  - runs `ensureSleepSchedule` (PLAN-005): creates the one `SleepSchedule` if none exists, taking bedtime from `NotificationPreferences.bedtimeHour/Minute`. After that, the preference's bedtime fields are no longer read (TD-016).
- The onboarding gate is separate. It checks whether a non-deleted `UserProfile` exists, and seeding never creates a profile.

## Non-SwiftData state (V)

- **UserDefaults:** only `DayScopedFlag` keys (`anchor.dayflag.<key>.<startOfDay epoch>`).
  - These are legacy. Their only remaining reader is `RoutineRepository.backfillRoutineCompletions`, and nothing clears them.
- **Not used:** `@AppStorage`, `@SceneStorage`, Keychain, and direct file I/O.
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
