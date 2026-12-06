# PLAN-009: Hardening — the debt that needs no decision from you

- **Status:** Done (committed on local `main`)
- **Created:** 2026-12-07
- **Approved:** 2026-12-07, by you: "lets proceed with whatever you can do now, without me." Read as approval for the items below that need no product, data-deletion or schema decision; those are listed under "Left for you" and not started.
- **Related:** `engineering/technical-debt/README.md` (TD-002, TD-005, TD-007, TD-008, TD-012, TD-017, TD-019). PLAN-001: every phone-only phase (0–6) is done; Phase 5b waits on spikes S-1/S-2 and decisions D-01/D-03.

## Goal

A suite that is green on any date, readable at the largest text sizes, and date logic that tests can pin to a fixed day, without changing what the app does on a normal day.

## Acceptance criteria

- The full suite passes on any date: no failures from the real clock (TD-012).
- At AX5, notices with an action and the onboarding title wrap instead of squeezing or truncating (TD-017).
- The README describes the app as it is (TD-002).
- The legacy day-flag backfill runs once, then stops scanning UserDefaults on every launch; no keys are deleted (TD-008).
- The remaining direct `Date()` / `Calendar.current` sites in day-sensitive logic take an injectable clock or calendar, with tests at the day boundary (TD-005), and the untested pure helpers get tests (TD-007).
- `SeedData` reads the stored soft-delete status, not SwiftData's `isDeleted` (TD-019).
- No schema change, no new dependency, no network, no change to signing.

## Current state (evidence, verified 2026-12-07 at `3703f81`)

- **TD-012:** `CaptureInterpreterTests` compare with `isDateInToday` / `isDateInTomorrow` (real date); the two tests fail in every run since PLAN-002.
- **TD-017:** `AnchorNotice` keeps its action beside the message at every size; onboarding's title and intro truncate at AX5 (PLAN-005 pass).
- **TD-008:** `RoutineRepository.backfillRoutineCompletions` scans every UserDefaults key on each launch; nothing writes `DayScopedFlag` any more (only `enabledFlags` is called).
- **TD-005 / TD-007:** listed sites in the debt register; tests exist for `StreakMath`, `PeriodicTask`, `SeedData`, but not `TodayComposer`, `WorkoutProgression`, `NutritionMath`, `SkincareRotation`, `GymDay`.

## Impact

- **Direct:** tests, `AnchorNotice`, onboarding view, README, `RoutineRepository`, the listed model/helper date sites, `SeedData`.
- **Persistence:** none to the schema. TD-008 adds one UserDefaults marker; no key is removed.
- **Dates/time:** TD-005 changes signatures only; defaults keep today's behavior (`Date()` / `.current` at the app's entry points).
- **Notifications/privacy:** unchanged.
- **Accessibility:** TD-017 improves AX sizes; default sizes unchanged.

## Implementation steps

**M1 — quick wins**
1. TD-012: compare drafts with dates derived from the test's fixed `now`. Test-only.
2. TD-017: `AnchorNotice` stacks its actions under the message at accessibility sizes (the `StatusLine` pattern); onboarding's title and intro wrap.
3. TD-002: README rewritten to the current app and pointing at `engineering/`.
4. TD-008: a one-time marker after the backfill has run; later launches skip the scan.

**M2 — dates and tests**
5. TD-005: thread `now`/`calendar` (defaulted) through the remaining sites, one area at a time.
6. TD-007: tests for `GymDay`, `NutritionMath`, `SkincareRotation`, `WorkoutProgression`, `TodayComposer` where pure, including a day-boundary case each.
7. TD-019: `SeedData` reads the sync status.

**Close:** one full run, one reviewer pass (sonnet), debt register and change record, commit. On `main`, as you prefer commits only.

## Validation

- Targeted tests per step; the full suite once at the end must be fully green (no expected failures any more).
- Simulator at AX5 for the notice and onboarding, dark mode.

## Left for you (not started)

- **TD-018** (a forgotten open status pushes bedtime later): product choice, e.g. stop counting it 30 min after its estimate, or end it at wind-down with Undo.
- **TD-020** (ledger pruning): deletes stored rows.
- **TD-013 / TD-016** (unused stored fields): removing them is a schema change; the recommendation is to leave them.
- **TD-004, TD-010, TD-015** (save-error surfacing, ID de-duplication of schedule models, midnight attribution): each changes behavior in a way you'd want to see first.
- **TD-011** (AGENTS.md written for the web): your agent instructions; edit on request only.

## Risks and rollback

- Signature changes with defaults could hide a call site that should pass the clock: the reviewer pass checks the call sites.
- Each step is its own small change; revert by commit.

## Progress log

- 2026-12-07, drafted and started on your instruction above.
- 2026-12-07, M1:
  - TD-012: dates in the two tests are now derived from the fixed `now`. All 8 `CaptureInterpreterTests` pass.
  - TD-017: notice actions stack and the onboarding text wraps. At AX5 on iPhone 17 (dark mode) the title wraps and Continue can be reached by scrolling. The simulator was put back to its original text size, `large`.
  - TD-002: README rewritten.
  - TD-008: the backfill now runs once, behind a marker. All 9 `RoutineHistoryTests` pass.
- 2026-12-07, M2:
  - TD-019 is wider than recorded. A probe test showed that, once a model is in a context, a Swift read of `isDeleted` returns false after a soft delete. Predicates were not affected.
  - `ExecutionFactsRepository` was counting undone statuses, exceptions, "add time" changes and house-task completions.
  - The fix is `SyncableRecord.isSoftDeleted`, used in that repository, in SeedData, in the ledger and in ScheduleRepository. Two tests cover it.
  - TD-005: `now` and the calendar are threaded through GymDay, the checklist, late night, WorkoutProgression and the store's writes.
  - TD-007: added `DayLogicTests` (9 tests).
- 2026-12-07, close-out:
  - Full suite: 421 tests. 420 passed, 0 failed, 1 skipped (the fixture generator). It is fully green for the first time since PLAN-002.
  - One reviewer pass (sonnet). It found no high-severity issues. Medium: the TD-008 marker was set even when the save failed. Fixed: the marker is now set only after a successful save. `RoutineHistoryTests` and `DayLogicTests` (18 tests) pass again.
  - Also fixed: the weight write now uses the store clock.
  - Left as noted:
    - View entry points keep the real clock.
    - About 50 `isDeleted` reads remain on types that are never soft-deleted.
    - An `AnchorNotice` with a title but no action would draw an empty row. No such call exists today.

## Outcome

Every acceptance criterion is met:
- The suite passes on any date.
- Text at AX5 wraps.
- The README is current.
- The backfill runs once and keeps the legacy keys.
- The date sites can be injected.
- The helpers are tested.
- Soft deletes are read from the sync status.

There was no schema change, no new dependency, no network use and no signing change.

One behavior change on a normal day, which is a bug fix: undone actions no longer feed the execution patterns.

The items under "Left for you" are unchanged.
