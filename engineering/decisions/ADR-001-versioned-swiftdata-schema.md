# ADR-001: Versioned SwiftData schema and migration policy

- **Status:** Accepted
- **Date:** 2026-12-06
- **Decision owner:** The user. Accepted 2026-12-06; the user replied "Accept ADR-001".
- **Scope:** `Anchor/Models/`, `AnchorApp.swift`, `Utilities/PreviewContainer.swift`, `AnchorTests/`
- **Related:** PLAN-001 (Phase 0), PLAN-002 steps 3–5, TD-003, candidate C-03, `engineering/architecture/PERSISTENCE.md`

## Context

These facts were verified at commit `8da4ee3`:

- `AnchorSchema.make()` registers all 27 `@Model` types in one flat `Schema`. Nothing in the codebase uses `VersionedSchema`, `SchemaMigrationPlan` or `MigrationStage`.
- `AnchorApp.init` calls `fatalError` if the container fails to open.
- `SeedData.swift:35` says SwiftData "applies one default UUID to every migrated row". Every launch then runs `uniquifyAllRecordIDs` to repair this. So at least one schema migration has already happened with no plan behind it.
- The roadmap (PLAN-001, Phases 2 and 4) adds and changes models, for example status, sleep, goals and recurrence.
- The store holds the user's only copy of their history. There is no backup or sync.

A change that SwiftData can't migrate on its own would crash the app at every launch, and there would be no way to recover from inside the app.

## Decision

1. **All persistence goes through a versioned schema.**
   - Add `AnchorSchemaV1: VersionedSchema` with `versionIdentifier = Schema.Version(1, 0, 0)`. Its `models` are exactly the 27 types registered today.
   - Add `AnchorMigrationPlan: SchemaMigrationPlan` with `schemas = [AnchorSchemaV1.self]` and `stages = []`.
   - The app container passes `migrationPlan: AnchorMigrationPlan.self`.
   - `AnchorSchema.make()` stays as the single entry point and returns `Schema(versionedSchema: <current version>.self)`.
2. **V1 lists the live top-level model types (freeze on V2).**
   - V1 doesn't copy model definitions; it lists the existing top-level types.
   - **Rule:** before any schema version after V1 is added, V1 must be frozen first. That means copying its model definitions into the `AnchorSchemaV1` namespace exactly as they were, so the old version keeps describing the old store. The PLAN that introduces V2 must include that step.
3. **Every schema version needs a fixture.**
   - Before a schema change ships, a synthetic store made with the *previous* version is committed under `AnchorTests/Fixtures/`. `MigrationFixtureGenerator` produces it.
   - A test must open a copy of that fixture with the new container and check that representative records and relationships survive.
4. **No destructive fallback.**
   - Code never deletes, resets or replaces the user's store to get past an open or migration failure.
   - On failure the app logs the error and shows a screen saying nothing was deleted (PLAN-002 step 5).
   - Recovery is a deliberate, separately approved action.
5. **Prefer lightweight changes.**
   - New properties are optional or have defaults.
   - Renames use `@Attribute(originalName:)`.
   - A custom `MigrationStage` is used only when a lightweight change can't express the change. Its plan must explain why.

## Alternatives considered

### Option A — Versioned schema, V1 lists live types, freeze on V2 (chosen)
- **Benefits:** small diff now. Model code doesn't move. The approach is standard SwiftData practice.
- **Costs/risks:** someone could forget to freeze V1 before V2 (mitigated by rule 2 and the fixture test). Whether an existing unversioned store opens cleanly under a V1-only plan is **Unknown** until PLAN-002 step 4's fixture test runs.
- **Why accepted:** it gives the most protection for the least churn.

### Option B — Freeze V1 now by moving all models into the `AnchorSchemaV1` namespace
- **Benefits:** the freeze rule is satisfied from day one.
- **Costs/risks:** large diff. It's also **Unknown** whether nesting the types changes SwiftData entity names. The fixture shows entity names are the bare class names, such as `UserProfile` and `WorkoutSession`. If nesting changed them, existing stores would fail to open.
- **Why rejected:** that risk and cost aren't justified before there is a V2.

### Option C — Stay unversioned and rely on automatic lightweight migration
- **Benefits:** no work now.
- **Costs/risks:** a change that can't be inferred crashes the app at launch. There is nowhere to put a custom migration. History shows a migration already happened with no plan.
- **Why rejected:** this is the TD-003 risk itself.

## Consequences

### Positive
- Every future model change goes through an explicit, tested migration path.
- A failure to open the store no longer means a crash loop or silent data loss.

### Negative / trade-offs
- Each schema change carries more ceremony: freeze, fixture, migration test.
- A binary fixture (~200 KB) is committed for each schema version.

### Operational and migration implications
- The first build with V1 opens existing stores through the migration plan with no stages. The fixture test in PLAN-002 step 4 must pass before that build goes on a device.
- The user checks on the device with existing data after taking a backup.
- To roll back, reinstall the previous build. No migration stage runs in V1, so the store isn't rewritten.

## Revisit conditions
- SwiftData behavior changes, for example new versioning APIs or changes to how entity names are derived.
- Sync or multi-device storage gets approved (see D-01 and C-05), which may need a different persistence strategy.
- Custom migrations become frequent enough to need a different approach.

## Verification
- The fixture migration test is in `AnchorTests` and runs on every test run.
- Reviewers check that schema changes include a new version, the V1 freeze (when going to V2), a fixture, and a migration test.
- `grep` finds no `context.delete`, store-file removal or reset paths tied to open failures.

## Amendments

- **2026-12-06 (implementation evidence, PLAN-002 step 8).** This doesn't change the decision. It records evidence that replaces the reasoning in "Operational and migration implications":
  - That section's rollback claim says the store "isn't rewritten". Opening through the plan may write version metadata, so that claim isn't guaranteed. Rollback is still safe, but the evidence is a test now, not the reasoning: `SchemaMigrationTests.testV1OpenedStoreStillOpensWithPreVersioningContainer` shows that a store opened as V1 still opens with the pre-versioning container.
  - A store from the first build (`92a465f`, 20 models) also opens as V1. Covered by `testInitCommitStoreOpensAsV1` with fixture `AnchorStore-v0-init.store`. Stores from older builds still migrate automatically under the plan.
- **2026-12-06 (implementation evidence, PLAN-005: schema V2).** This doesn't change the decision. It records how V2 followed it and one finding:
  - V1 was frozen first (`Models/AnchorSchemaV1.swift`, copies taken at `9ef35f3`), and a V1 fixture (`AnchorStore-v1.store`) was generated before any model changed. V2 adds `StatusEvent`, `SleepSchedule` and one defaulted property, through one lightweight stage.
  - **Finding:** with two versions, SwiftData no longer infers a migration for a pre-versioning store whose shape matches neither (the first build's 20 models). `AnchorStoreOpener` handles it: it opens once through `AnchorV1BridgePlan` (V1 only, as Phase 0–2 builds did), then through the full plan. Still nothing is deleted or reset (rule 4). Covered by `testInitCommitStoreOpensThroughBridge`.
  - **Rollback to a Phase 0–2 build** keeps every V1 record, but records only V2 knows about are lost (`testRollbackToV1BuildKeepsV1RecordsAndDropsV2OnlyRecords`). That is the expected trade-off; back up the device before the first V2 launch.
- **2026-12-06 (implementation evidence, PLAN-006: schema V3).** This doesn't change the decision. V2 was frozen first (`Models/AnchorSchemaV2.swift`, copies taken at `825dbb3`) and a V2 fixture (`AnchorStore-v2.store`) was generated before any model changed. V3 adds `Goal`, `GoalTopic`, `GoalMilestone` and optional properties on `TimeBlock` and `ActivityCompletionEvent`, through one lightweight stage. **Finding:** the V1 bridge could take a failing V2 or later store down to V1's shape and lose newer records; `AnchorStoreOpener.mayUseV1Bridge` now allows it only for stores whose entities are all V1's (rule 4 still holds: nothing is deleted or reset). A Phase 3 build has no such guard, so rolling back after V3 loses V2 and V3 records (`testRollbackToPhase3BuildAfterV3`); back up first.
- **2026-12-06 (implementation evidence, PLAN-007: schema V4).** This doesn't change the decision. V3 was frozen first (`Models/AnchorSchemaV3.swift`, copies taken at `68ca09d`) and a V3 fixture (`AnchorStore-v3.store`) was generated before any model changed. V4 adds four defaulted properties to `NotificationPreferences` through one lightweight stage. A Phase 4 build has the bridge guard, so after a rollback it shows the error screen instead of losing data (`testRollbackToPhase4BuildAfterV4`).
- **2026-12-06 (implementation evidence, PLAN-008: schema V5).** This doesn't change the decision. V4 was frozen first (`Models/AnchorSchemaV4.swift`, copies taken at `8d45100`) and a V4 fixture (`AnchorStore-v4.store`, with non-default briefing settings) was generated before any model changed. V5 adds four defaulted properties to `SuggestionPreferences` through one lightweight stage. A Phase 5a build refuses a V5 store and shows the error screen; nothing is lost (`testRollbackToPhase5aBuildAfterV5`).
- **2026-12-11 (implementation evidence, PLAN-012: schema V6).** This doesn't change the decision. V5 was frozen first (`Models/AnchorSchemaV5.swift`, copies taken at `a40c058`) and a V5 fixture (`AnchorStore-v5.store`) generated from the unchanged V5 code before any model changed. V6 adds four defaulted fields to `NotificationPreferences` (`wakeCheckEnabled`, `wakeCheckDelayMinutes`, `sleepQuestionEnabled`, `followUpEnabled`) through a lightweight `v5ToV6` stage. `testV5StoreMigratesToV6` and the extended `testEveryOlderFixtureOpensAsCurrent` cover it; `WakeCheckUpgrade` sets the wake check and sleep question from the alarm setting once per install. Rollback to a PLAN-008 build is expected to behave as for V5: its plan can't open a V6 store, so it should show the error screen with nothing lost. This is expected, not verified: no test covers it (`testRollbackToPhase5aBuildAfterV5` covers V5 only).
- **2026-12-11 (implementation evidence, PLAN-016 task 1: schema V7).** This doesn't change the decision. V6 was frozen first (`Models/AnchorSchemaV6.swift`, copies taken at `a046e15`) and a V6 fixture (`AnchorStore-v6.store`) was generated from the unchanged V6 code before any model changed. V7 adds the `WalkDay` model, `Exercise.placeRaw` and `UserProfile.trainingPlaceRaw` (default `"gym"`), and seven defaulted walk fields on `NotificationPreferences`, through a lightweight `v6ToV7` stage. `testV6StoreMigratesToV7` and the extended `testEveryOlderFixtureOpensAsCurrent` cover it. Rollback to a V6 build is expected to show the error screen with nothing lost; not tested.
- **2026-12-11 (implementation evidence, PLAN-019 task 1: schema V8).** This doesn't change the decision. V7 was frozen first (`Models/AnchorSchemaV7.swift`, copies taken at `6d1401d`) and a V7 fixture (`AnchorStore-v7.store`) was generated from the unchanged V7 code before any model changed. V8 adds the `UsualDay` model and the defaulted `DailyChecklistItem.isActive` (true), through a lightweight `v7ToV8` stage. `testV7StoreMigratesToV8` and the extended `testEveryOlderFixtureOpensAsCurrent` cover it. Rollback to a V7 build is expected to show the error screen with nothing lost; not tested.
