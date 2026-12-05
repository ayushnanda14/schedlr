# Persistence and SwiftData

**Status:** Verified baseline. Last verified 2026-12-06 at commit `8da4ee3`.
Labels: V = Verified · D = Documented · P = Proposed · U = Unknown.

## Container (V)

- **Created in** `Anchor/AnchorApp.swift:11-18`, as `ModelConfiguration(schema: AnchorSchema.make(), isStoredInMemoryOnly: false)`.
  - It sets no URL, `cloudKitDatabase` or `groupContainer`, so the store goes in the default SwiftData location.
- **If container creation fails, the app crashes.** It calls `fatalError("Could not create ModelContainer: …")`. There is no reset, fallback or recovery UI.
- **Injected with** `.modelContainer(...)`. `mainContext` is also given to `NotificationCenterBridge`.
- **Previews:** in memory, set up in `Utilities/PreviewContainer.swift`.
- **Tests:** in memory, using `ModelConfiguration(isStoredInMemoryOnly: true)`.

## Schema and migration (V)

- **Schema:** `Models/AnchorSchema.swift` (`AnchorSchema.make()`) registers all 27 models in a single flat `Schema`.
- **No migration plan.** There is no `VersionedSchema`, `SchemaMigrationPlan` or `MigrationStage` anywhere. Every schema change relies on SwiftData's automatic lightweight migration.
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
7. **Saves are explicit.** Writes call `LocalSwiftDataStore.save()`, which is `try? context.save()`, so save errors are swallowed.
   - ScheduleRepository uses `saveScheduleChanges()`, and the other repositories also call `context.save()` directly.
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

The full list of fields with their types and defaults is in the source. This table is kept short on purpose so it does not drift out of date.

## Write sites (V)

| Writer | Models written |
|---|---|
| `LocalSwiftDataStore` | ChecklistCompletionEvent, PeriodicTaskCompletionEvent, NotificationEvent, ActionEvent, WeightEntry, SkincareNightLog, WorkoutSession, SetLog, UserProfile (weight); `persist(_:)` for any model |
| `ScheduleRepository` ext. | Activity, PlanTask, TimeBlock, ScheduleConstraint, DayException, ScheduleChangeEvent |
| `RoutineRepository` ext. | RoutineStep, RoutineCompletionEvent |
| `ActivityEventRepository` ext. | ActivityCompletionEvent, ScheduleChangeEvent |
| `SuggestionCoordinator` | SuggestionPreferences, RoutineSuggestionRecord, LearnedPreference, SuggestionResponseEvent |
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
- The onboarding gate is separate. It checks whether a non-deleted `UserProfile` exists, and seeding never creates a profile.

## Non-SwiftData state (V)

- **UserDefaults:** only `DayScopedFlag` keys (`anchor.dayflag.<key>.<startOfDay epoch>`).
  - These are legacy. Their only remaining reader is `RoutineRepository.backfillRoutineCompletions`, and nothing clears them.
- **Not used:** `@AppStorage`, `@SceneStorage`, Keychain, and direct file I/O.
- **Pending notification requests:** state managed by the OS, not app data.

## Migration risks (V facts → risk assessment)

| Risk | Basis | Severity |
|---|---|---|
| Any change that lightweight migration cannot infer makes container creation fail, which crashes on launch via `fatalError`, with no path to recovery. | No migration plan, plus `fatalError` | High |
| Duplicate UUIDs in the 6 schedule models would not be repaired. | `uniquifyAllRecordIDs` scope | Medium (U whether it happens) |
| Save failures are invisible to the user and to logs. | `try? context.save()` | Medium |
| UUID links have no referential integrity. Orphaned events are possible. | Convention 3 | Low to medium. This is mitigated by soft delete. |

## Change protocol

Any change to the persisted schema needs an impact analysis before implementation (see `.claude/rules/swiftdata.md`, skill `impact-analysis`). The analysis must cover:
- existing local stores and installed app versions
- optionality and default values for new properties
- whether lightweight migration can infer the change, or whether a `VersionedSchema`/`SchemaMigrationPlan` must be introduced first (ADR candidate C-03)
- relationship and delete-rule compatibility, and the soft-delete convention
- data preservation and rollback limits
- tests using representative pre-change data

Never reset the user's store to make a schema change look successful.
