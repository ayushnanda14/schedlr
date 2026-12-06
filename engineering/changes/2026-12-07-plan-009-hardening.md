# Change: Hardening (PLAN-009)

- **Date:** 2026-12-07
- **Commit / PR:** a single commit on local `main`. There is no PR, by your choice, and it was not pushed.
- **Status:** Implemented
- **Related task:** PLAN-009 (TD-002, TD-005, TD-007, TD-008, TD-012, TD-017, TD-019)
- **Related ADRs:** none. No schema change.

## Why

This change clears the debt that needed no decision from you, so that a red test means a real regression.

## What changed

- **Tests on any date (TD-012):** two capture tests now compare against the test's fixed time, not the real date.
- **Largest text sizes (TD-017):** at accessibility sizes, notice actions sit under the message. Onboarding's title and intro wrap, and its first page scrolls when it doesn't fit.
- **README (TD-002):** rewritten to describe the current app, with links into `engineering/`.
- **One-time backfill (TD-008):** the legacy day-flag scan runs once, then sets `anchor.routineBackfill.v1.done`. If its save fails, the marker isn't set. The legacy keys are kept.
- **Soft deletes (TD-019):** in Swift code, `isDeleted` reads SwiftData's own flag, which a soft delete doesn't set (confirmed by a probe test). The new `SyncableRecord.isSoftDeleted` reads the sync status instead. It is used in:
  - `ExecutionFactsRepository`. This fixes undone statuses, late-work exceptions, "add time" changes and house-task completions being counted by the Phase 6 patterns.
  - SeedData.
  - The notification ledger.
  - ScheduleRepository.
- **Injectable dates (TD-005):** the following take `now` and a calendar, with defaults:
  - GymDay
  - the checklist's "done today"
  - the late-night reset
  - WorkoutProgression
  
  The store's weight, skincare and workout writes use its clock.
- **Tests (TD-007):** `DayLogicTests` covers these in a non-UTC time zone:
  - the gym split
  - the checklist
  - late night
  - workout sessions and sets
  - the deload nudge
  - the store's midnight writes
  - nutrition math
  - skincare rotation

## Validation

- **Full suite:** 421 tests. 420 passed, 0 failed, and 1 skipped: the fixture generator, which is skipped by design.
- **After the review fix:** `RoutineHistoryTests` and `DayLogicTests` (18 tests) pass.
- **Simulator:** iPhone 17 at AX5 in dark mode. The onboarding title wraps, and Continue can be reached by scrolling. The text size was restored afterwards.
- **One reviewer pass (sonnet):** its medium finding was fixed, and the low findings are noted below.

## Data and compatibility

- No schema change.
- One new UserDefaults key. Nothing is deleted.
- On a normal day the app behaves the same, apart from the soft-delete fix.

## Remaining

- Views still read the real clock at their entry points, which is intended.
- About 50 Swift-side `isDeleted` reads remain on types that are never soft-deleted. If one of those types gets a delete, switch its reads to `isSoftDeleted`.
- The items under "Left for you" in PLAN-009 (TD-004, 010, 011, 013, 015, 016, 018, 020) are unchanged.
