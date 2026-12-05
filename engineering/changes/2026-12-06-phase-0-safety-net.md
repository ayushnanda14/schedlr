# Change: Phase 0 — Safety net

- **Date:** 2026-12-06
- **Commit / PR:** branch `phase-0-safety-net`, commits `d359caf` … (see `git log 4366473..phase-0-safety-net`)
- **Status:** Implemented. The device check is still pending; you need to do it.
- **Related task:** PLAN-002 (Phase 0 of PLAN-001)
- **Related ADRs:** ADR-001 (Accepted, amended with implementation evidence)

## Why

Future phases will change the data model. Before this change, the store had no migration plan, a store that failed to open crashed the app every time, save errors were silently dropped, and the streak and due-date logic had no tests.

## What changed

- **Persistence:**
  - The store now uses a versioned schema, `AnchorSchemaV1` (1.0.0, the same 27 models), with `AnchorMigrationPlan`.
  - The app opens the store through that plan.
- **Migration fixtures:** two synthetic stores are committed, one from the schema at `8da4ee3` and one from the first build, `92a465f`. Tests show both open as V1 with their records intact, and a V1-opened store still opens with the old unversioned container.
- **Failure handling:**
  - Every save goes through `ModelContext.saveLogged()`, which logs failures with `os.Logger`. The log stays on the device and contains no personal data in public fields.
  - The `fatalError` when the store can't open is replaced by `StoreUnavailableView`, which says nothing was deleted and offers no reset.
- **Tests:**
  - New suites: `StreakMathTests`, `PeriodicTaskDueTests`, `SeedDataTests`, `SchemaMigrationTests`.
  - `PeriodicTask` gained `now:`/`calendar:` forms of its due-date logic. The app behaves the same.
- **Cleanup:**
  - Removed the unused in-model streak methods (the persisted property is kept) and `PlaceholderTabView`.
  - Untracked 4,351 `.derivedData/` files. `AGENTS.md` and `docs/` stay tracked.

## Impact

- **Views:** `AnchorApp` (optional container, error screen), new `StoreUnavailableView`; `RootView` and `TodayView` changes are logging only.
- **Models / persistence:** schema identical; opened through the migration plan. No stored properties changed.
- **Services / calculations:** logging only; `PeriodicTask` overloads.
- **Navigation / app lifecycle:** the `.modelContainer` modifier moved from the scene to `RootView`. On a failed open, the notification delegate isn't set.
- **Platform permissions / background behavior:** none.
- **Project:** `project.yml` bundles `AnchorTests/Fixtures` as a resources folder. Signing team unchanged.

## Decisions

ADR-001 (versioned schema and migration policy), accepted by you. The other Phase 0 choices are recorded as approved in PLAN-002.

## Validation

- Baseline at `8da4ee3`: 89 tests, 87 passed, 2 failed.
- Final: 112 tests, 1 skipped (the fixture generator), 2 failed. The same two pre-existing date-dependent `CaptureInterpreterTests` fail as in the baseline (TD-012).
- Command: `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath <outside repo>`
- The `reviewer` agent reviewed the diff and found no Critical or High issues. Its Medium finding was disproven by a test, and the Low findings are fixed or logged as debt.
- **Not run:**
  - Install on your iPhone over the existing data. **Back up first**, then confirm history, streaks and workouts.
  - Visual check of `StoreUnavailableView` with Dynamic Type and in dark mode.

## Risks and follow-up

- The device check is the last gate before relying on this build.
- Before V2: freeze V1 and generate `AnchorStore-v1` with `ANCHOR_FIXTURE_NAME` (ADR-001).
- `xcodegen generate` still drops the signing team. You restore it by hand, or put it in `project.yml` (that needs your approval).
- Open debt: TD-012 (red tests), TD-005 remainder (Phase 1 should pass `now:` in `NotificationScheduler`), TD-004 user feedback.
