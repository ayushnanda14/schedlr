# PLAN-002: Phase 0 — Safety net

- **Status:** Done (device check pending: user)
- **Created:** 2026-12-06
- **Approved:** 2026-12-06. The user replied "Approve as recommended". Approved options: keep `AGENTS.md`/`docs/` tracked (remove them from `.gitignore`), add a store-open error screen, include the dead-code cleanup. ADR-001 still needs the user to accept it once it is drafted, before step 4.
- **Related:** PLAN-001 §4 Phase 0. Tech-debt items TD-001, TD-003, TD-004, TD-005, TD-006, TD-007, TD-009. ADR candidate C-03. `.claude/rules/swiftdata.md`, `.claude/rules/testing-and-build.md`.

## Goal

Make the later phases safe for the data already on the phone. Version the schema before any model changes. Make save and open failures visible instead of silent. Pin down the date and streak logic with tests. Clean up the repo so builds don't dirty git.

Normal app behavior should not change. The only new user-visible surface appears when the store can't be opened (step 5).

## Acceptance criteria

- [ ] A baseline build and test run is recorded before any change, with exact results.
- [ ] `.derivedData/` is no longer tracked, and building no longer changes `git status`.
- [ ] The app opens its store through `Schema(versionedSchema: AnchorSchemaV1.self)` and `AnchorMigrationPlan`, and the V1 model list is identical to today's 27 models.
- [ ] A test opens a **store file created by the current, pre-change build** with the new versioned container, and confirms the representative records survive.
- [ ] Every save site either handles errors or logs them with `os.Logger`. No `try? …save()` remains.
- [ ] If the container can't open, the app logs the error and shows a non-destructive error screen. It does not crash, and it never deletes or resets the store.
- [ ] There are new deterministic tests for `StreakMath`, `PeriodicTask` due logic, and `SeedData` idempotency, all using a fixed clock or calendar.
- [ ] All existing tests still pass, or any failure that was already in the baseline is recorded and left alone.

## Current state (evidence, verified 2026-12-06 at `8da4ee3`)

- **Container:** `AnchorApp.swift:11-18` builds `Schema` from `AnchorSchema.make()` (a flat list of 27 models). Errors go to `fatalError`. There is no `VersionedSchema` or `SchemaMigrationPlan` anywhere.
- **Other `AnchorSchema.make()` callers:** `PreviewContainer.swift:7-10` (`try!`, in memory) and every test `setUp` (in memory).
- **Save sites, 10 direct plus 10 indirect:**
  - `LocalSwiftDataStore.swift:58, 117, 512` (`try?`)
  - `ScheduleRepository.swift:371` (`try?`)
  - `NotificationScheduler.swift:144, 155` (`try?`)
  - `TodayView.swift:623, 675` (`try?`)
  - `RootView.swift:54` (throws)
  - `SeedData.swift:26` (throws, but its caller `RootView.swift:34` uses `try?`)
  - `SuggestionCoordinator` calls `store.save()` 10 times. That routes through `LocalSwiftDataStore.save()` at :512.
- **Logging:** none. Nothing uses `os.Logger`.
- **PeriodicTask due logic:** `nextDueDate`, `isOverdue`, `isDueTodayOrOverdue`, `daysOverdue` and `isSeverelyOverdue` call `Date()` and `Calendar.current` directly. There are 30 references outside the model.
- **StreakMath:** pure, with `calendar` defaulting to `.current`. It has no tests.
- **Dead code:** `DailyChecklistItem.toggleCompletion`, `completeToday` and `undoTodayCompletion` have no callers. `PlaceholderTabView` is only referenced by its own preview.
- **Git:** `.derivedData/` has 4,351 tracked files. `AGENTS.md` and `docs/` are tracked but listed in `.gitignore`.
- **Tests:** XCTest only. In-memory containers. `FixedAnchorClock`. The `AnchorTests` target has no resources configured in `project.yml`.

## Impact

- **Direct:**
  - `AnchorApp.swift`
  - `Models/AnchorSchema.swift`, which becomes the versioned schema plus the migration plan
  - `Utilities/PreviewContainer.swift`
  - `Services/LocalSwiftDataStore.swift`, `ScheduleRepository.swift`, `NotificationScheduler.swift`, `SeedData.swift` (save handling)
  - `Views/RootView.swift`, `Views/TodayView.swift` (save handling)
  - `Models/PeriodicTask.swift` (new `now:`/`calendar:` overloads, behavior unchanged)
  - `Models/DailyChecklistItem.swift`, where the dead methods are removed. The **persisted property `streakIncrementedOn` stays**.
  - `Views/PlaceholderTabView.swift`, which is deleted
  - a new `Utilities/AnchorLog.swift`
  - a new store-error view
  - `project.yml`, which gains test resources
  - `.gitignore`
- **Indirect:** every test `setUp` that calls `AnchorSchema.make()`. This keeps working if `make()` is kept as a wrapper.
- **Persistence:** **this touches the on-disk store.** If V1 differs from the current store in any way, the app won't open its data. Mitigations: V1 lists exactly the same types; the fixture test runs before the app change ships; there is no destructive fallback.
- **Dates and time:** no behavior change. The new overloads only add injection points.
- **Notifications, permissions, privacy:** none. `os.Logger` writes to the device's unified log only, so there is no network use. Logs must not contain personal record content, only error descriptions and model type names.
- **Accessibility and UX states:** the new store-error screen needs Dynamic Type, VoiceOver and light/dark support.

## Options considered

### Versioning approach
- **A. V1 lists the existing top-level model types (recommended).** `enum AnchorSchemaV1: VersionedSchema { static let versionIdentifier = Schema.Version(1, 0, 0); static var models = [UserProfile.self, …] }`. This is a small diff, and the model code stays where it is. Cost: when V2 arrives, V1 must first be **frozen** by copying the V1 model definitions into the `AnchorSchemaV1` namespace. The V2 plan must do that, and the ADR will record the rule.
- **B. Freeze now.** Move all 27 `@Model` classes inside `AnchorSchemaV1` and add `typealias`es. The diff is large. There is also a risk (**U**) that nesting changes SwiftData's entity names and breaks store compatibility. Rejected for Phase 0.

### Container open failure
- **A. Non-destructive error screen plus log (recommended).** The screen says "Anchor couldn't open your data. Nothing has been deleted." and shows the error code. There is no reset button.
- **B. Keep `fatalError`, add a log line first.** No UI work, but the app stays in a crash loop.

### Migration fixture
- **A. Commit a binary fixture store (recommended).** A one-time generator test is skipped by default and is enabled with an environment variable. It writes a store with representative records, made from the **current** code before any schema change. The store is checkpointed into one `.store` file and added as an `AnchorTests` resource through `project.yml`, followed by `xcodegen generate`.
- **B. Build the fixture at test time.** Rejected: it would be built with the new code, so it can't prove that old stores open.

## Decisions required

| Decision | Recommendation | Status |
|---|---|---|
| ADR-001: Versioned SwiftData schema and migration policy (C-03): V1 approach A, freeze-on-V2 rule, migration test required for every schema change, no destructive fallback | Accept | ADR to draft as Proposed in step 3. It needs your approval before step 4. |
| `AGENTS.md` and `docs/`: keep them tracked by removing them from `.gitignore`, or untrack them? | Keep them tracked. `CLAUDE.md` and the engineering docs cite them. | Approved 2026-12-06 |
| Store-open failure behavior | Option A (error screen) | Approved 2026-12-06 |
| Include the dead-code cleanup (TD-006 methods, TD-009 `PlaceholderTabView`) in this phase | Include it. It's small and has been verified unused. | Approved 2026-12-06 |

## Implementation steps

Each step is its own commit and can be reviewed on its own.

1. **Baseline (read-only).** Run `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 15' -derivedDataPath /tmp/anchor-dd`. Record the exact results in this plan. Any test that already fails gets a note and is left as is.
2. **Repo hygiene.** Run `git rm -r --cached .derivedData` and apply the agreed `.gitignore` change. Only the git index changes; no source changes.
3. **Fixture first.**
   - Add the skipped fixture-generator test.
   - Generate the fixture with the **unchanged** schema: profile, checklist items with completion events, periodic tasks with events, a workout session with set logs, one TimeBlock/PlanTask, preferences, and a suggestion record.
   - Add it as a test resource in `project.yml` and run `xcodegen generate`. Check that the generated diff contains only the resource. Re-check that the signing team is unchanged.
   - Draft ADR-001 as Proposed.
4. **Versioned schema** (after ADR-001 is accepted).
   - Add `AnchorSchemaV1` and `AnchorMigrationPlan` (schemas `[V1]`, stages `[]`).
   - Keep `AnchorSchema.make()` returning `Schema(versionedSchema: AnchorSchemaV1.self)`, so tests and previews don't change.
   - Pass `migrationPlan:` in `AnchorApp`.
   - Add a test that opens a copy of the fixture with the new container and checks record counts and key fields, including the `WorkoutSession` → `SetLog` relationship.
5. **Failure visibility.**
   - Add `AnchorLog` with `Logger(subsystem: "com.ayushnanda.Anchor", category: "persistence")`.
   - Replace every `try? …save()` with a do/catch that logs. Keep current control flow (no new user-facing errors), except for container open.
   - Replace the `fatalError` with the store-error screen.
6. **Tests for date and streak logic.**
   - Add `PeriodicTask` overloads `nextDueDate(now:calendar:)` and the rest. The existing properties delegate to them with `Date()`, so behavior is unchanged.
   - Add tests for `StreakMath` (consecutive days, gap, undo, deleted events), `PeriodicTask` (never completed, due today, overdue, severely overdue), and `SeedData` (seeding twice adds no duplicates; backfills are idempotent).
7. **Dead-code cleanup** (if approved). Remove the unused `DailyChecklistItem` methods (keep the property) and `PlaceholderTabView`.
8. **Close.**
   - Run the full test run again and compare with step 1.
   - Have the `reviewer` agent check the diff.
   - Update `PERSISTENCE.md` (versioned schema), `QUALITY.md` (tests), and TD-001/003/004/006/007/009 statuses.
   - Write the change record.

## Validation

- Run the full `AnchorTests` suite after each step from 3 onward, using the step 1 command.
- The fixture migration test must pass before step 4 is considered done.
- **Device check (manual, by you):** install the step 4 build over the current build on your iPhone. Confirm that existing history, streaks and workouts are intact before continuing. Back up the phone first. I can't do this check from here.
- Run `git status` after a build and confirm `.derivedData/` no longer shows up.

## Risks and rollback

| Risk | Mitigation and rollback |
|---|---|
| V1 doesn't match the existing on-device store, so the store won't open | The fixture test catches this before install, and the device check catches it before you rely on the build. The error screen (step 5) means no crash loop and no deletion. Rollback: reinstall the previous build. The store is untouched because no migration stage ran. |
| SwiftData's behavior when an unversioned store is opened through a migration plan whose only schema is V1 is **U** | Proven or disproven by the fixture test in step 4. If it fails, stop and revisit the approach. Don't work around it. |
| The `xcodegen generate` diff resets the signing team or other settings | Inspect the generated diff, as AGENTS.md notes. You re-select the team. |
| The fixture captures personal data | It is built from synthetic records only, never from your device store. |

## Progress log

- **Step 1 (2026-12-06):** baseline run on `8da4ee3`. The documented `iPhone 15` destination doesn't exist on the latest runtime, so the run used `platform=iOS Simulator,name=iPhone 17,OS=26.5`. Result: **89 tests, 87 passed, 2 failed (pre-existing)**. Both failures are in `CaptureInterpreterTests`: `testParsesTimedCommitment` (line 24, `isDateInTomorrow`) and `testUntimedHouseWorkBecomesFlexibleTask` (line 63, `isDateInToday`). Each checks a fixed test date against the real current date, so they started failing after the fixture date passed. They are left as is and recorded as TD-012.
- **Step 2:** `.derivedData/` untracked (4,351 files). `AGENTS.md` and `docs/` are no longer ignored. Commit `d359caf`.
- **Step 3:**
  - `MigrationFixtureGenerator` added.
  - The fixture `AnchorTests/Fixtures/AnchorStore-v0.store` was generated from the unchanged schema. All 27 entities are present: 1 profile, 1 session with 2 set logs, 25 exercises, plus plan task, time block, completion event and suggestion records. Its SQLite journal was checkpointed so the fixture is a single file.
  - `project.yml` adds the fixtures as a resources folder.
  - Running `xcodegen generate` removed `DEVELOPMENT_TEAM = PT666Q93MX` from the app's Debug and Release configs, and it was restored by hand so signing stays unchanged.
  - ADR-001 drafted as Proposed.
- **Step 4 (2026-12-06):**
  - ADR-001 accepted by the user ("Accept ADR-001").
  - `AnchorSchemaV1` (1.0.0, 27 live types) and `AnchorMigrationPlan` (no stages) added. `AnchorSchema.make()` now returns `Schema(versionedSchema: AnchorSchema.Current.self)`, and `AnchorApp` passes the migration plan.
  - New `SchemaMigrationTests` (3 tests) open a copy of the v0 fixture. All records survive, including the `WorkoutSession` → `SetLog` relationship and the UUID link from `TimeBlock` to `PlanTask`. The reopened store accepts writes. **This resolves the Unknown:** an unversioned store opens cleanly under a migration plan that has only V1.
  - Full run: 93 tests, 1 skipped (the generator), 2 failed (the known TD-012 failures only).
  - **Device check still pending (user):** after a backup, install this build over the current one and confirm history, streaks and workouts are intact.
- **Step 5 (2026-12-06):**
  - Added `AnchorLog` (os `Logger`, subsystem `com.ayushnanda.Anchor`, category `persistence`). It logs the operation name, error domain and error code as public, and the error description as private.
  - Added `ModelContext.saveLogged()`. All 8 `try? …save()` sites now use it. The store's `save()` and `saveScheduleChanges()` pass the caller's name through.
  - The seed `try?` in `RootView.onAppear` and the `print` in `createProfile` now log.
  - `AnchorApp` no longer calls `fatalError`. If the container fails to open, it logs the error and shows `StoreUnavailableView`, which says nothing was deleted and shows the error code. The screen has no reset button.
  - Not covered: `PreviewContainer` still uses `try!`/`try?`, which is preview-only.
  - Full run: 93 tests, 1 skipped, 2 known TD-012 failures, no new warnings in the changed files.
- **Step 6 (2026-12-06):**
  - `PeriodicTask` gets clock-injectable `nextDueDate(now:calendar:)`, `isOverdue`, `daysOverdue`, `isSeverelyOverdue` and `isDueTodayOrOverdue(now:calendar:)`. The existing properties delegate to them using `Date()`/`.current`.
  - One small change: `isDueTodayOrOverdue(calendar:)` now uses the passed calendar for the due-date addition as well. Before, it used `Calendar.current`. Its only callers (`NotificationScheduler`) pass `Calendar.current`-derived calendars (U whether they ever differ).
  - New tests:
    - `StreakMathTests` (8): consecutive days, same-day dedupe, gap, ordering, deleted and foreign events.
    - `PeriodicTaskDueTests` (5): never completed, before due, due day, overdue and severity, late-night boundary.
    - `SeedDataTests` (4): first seed counts, idempotent re-seed, one-time backfill of legacy dates, unique IDs.
  - Full run: 110 tests, 1 skipped, only the 2 known TD-012 failures.
- **Step 7 (2026-12-06):** removed the unused `DailyChecklistItem.toggleCompletion` / `completeToday` / `undoTodayCompletion`. Kept the persisted `streakIncrementedOn` and documented why. Deleted `PlaceholderTabView.swift`. No model properties changed, and the migration tests pass. Full run: 110 tests, 1 skipped, 2 known TD-012 failures.

- **Step 8 (2026-12-06):**
  - Independent review by the `reviewer` agent found no Critical or High issues.
  - **M1 (possible open failure for stores older than `8da4ee3`) tested and disproven.** The schema is identical from `595db7d` to `8da4ee3`. A fixture generated from the first commit, `92a465f` (20 models), opens as V1. The test and fixture were added.
  - **L1:** removed the stray empty `DevelopmentTeam` target attribute. The pbxproj diff against `8da4ee3` now contains only the fixtures resources phase, plus xcodegen's harmless switch of `Anchor.app` from `explicitFileType` to `lastKnownFileType`.
  - **L2:** a rollback test was added, and the ADR-001 amendment records it.
  - **L3:** the fixture generator now needs an explicit `ANCHOR_FIXTURE_NAME`.
  - **L4:** pre-existing. Noted under TD-005 for Phase 1.
  - Final run: **112 tests, 1 skipped, 2 failed (only the known TD-012 failures)**. The baseline was 89 tests with 87 passing.

## Outcome

Phase 0 is complete on branch `phase-0-safety-net`. See the change record `engineering/changes/2026-12-06-phase-0-safety-net.md`.
- All acceptance criteria are met except the device check. You do that by installing over the existing build, after a backup.
- Remaining debt: TD-002, TD-004 (user feedback on failed saves), TD-005, TD-007 (partial), TD-008, TD-010, TD-011, TD-012.
