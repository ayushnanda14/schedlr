# Quality Attributes and Engineering Constraints

**Status:** Verified baseline. Last verified 2026-12-06 at commit `8da4ee3`. Views, theme and tests re-verified for PLAN-004 (Phase 2) on `phase-2-ui-foundation`.
Labels: V = Verified · D = Documented · P = Proposed · U = Unknown.

## Constraints confirmed in code

| Constraint | Evidence | Label |
|---|---|---|
| Local-only: no network, sync, analytics or third-party SDKs | grep (see SYSTEM.md) | V |
| SwiftUI + SwiftData, iOS 26+ (PLAN-004 step 1), iPhone portrait | `project.yml` | V |
| XcodeGen spec in `project.yml` | file present, `xcodegen` installed | V |
| Reversibility: completions, captures, proposals and accepted suggestions can be undone | `UndoCoordinator`, undo methods in the store and coordinators, `rollbackJSON` | V |
| Calm notifications: quiet hours, a cap of 48 pending (movement dropped first), low-priority tasks batched, gentler wording tonight in late-night mode, movement suppressed during planned blocks, nothing for days already trained or skipped (PLAN-003) | `NotificationPlanner` | V |
| Permissions asked only on a tap: notifications lazily in a refresh, AlarmKit only on Allow in the alarm offer (PLAN-007) | `BriefingAlarmScheduler.answerOffer`, `requestAuthorization`; `sync` never prompts | V |
| Dynamic Type through Lato `relativeTo:` scaling; Reduce Motion respected | `AnchorFont`, `AnchorMotion` | V |
| Accessibility identifiers (`AnchorAID` and inline IDs), used by `AnchorUITests` | `docs/accessibility-qa.md`, `AnchorUITests/AnchorUITests.swift` | V |

## Quality goals and current state

| Goal | Current state | Label |
|---|---|---|
| **Data integrity**: routines and history must not disappear unexpectedly | Soft delete and event-sourced completions help. Since PLAN-002: versioned schema with fixture migration tests (ADR-001), a non-destructive error screen if the store can't open, and save failures logged. | V |
| **Predictable date behavior** | `AnchorClock` is injectable and used in the store and coordinators. `PeriodicTask` due logic now has `now:`/`calendar:` forms (PLAN-002), but the properties still use the real clock. Many other sites bypass it with `Date()` / `Calendar.current`, so those paths cannot be tested with a fixed clock: the `PeriodicTask` convenience properties, `DailyChecklistItem.isCompletedToday`, `GymDay.split`, `WorkoutProgression`, weight/skincare/workout writes, `SmartTodayList`, and the `NotificationScheduler` default `now` at call sites (it now passes `now`/`calendar` through, PLAN-003). | V |
| **Time-zone and DST behavior** | Not analysed. | U |
| **Responsiveness** | Composers and engines are called from view code. No profiling has been done. | U |
| **Accessibility** | Phase 2 QA pass on 2026-12-06: every main screen at AX5 in dark mode on the simulator. Four layout problems found and fixed (`docs/accessibility-qa.md`). VoiceOver reading order and Reduce Motion were checked in source only; they still need a device check. No automated accessibility audits. | V/D |
| **Privacy** | Holds today (see above). | V |
| **Testability** | The Domain layer is pure and well tested. See the gaps below. | V |

## Test inventory (V)

As of PLAN-006 M2 there are 313 unit tests: 1 skipped (the fixture generator) and 2 known failures (TD-012, `CaptureInterpreterTests`). There are also 10 UI tests in `AnchorUITests`; `testSwitchingTabs` is flaky (it times out opening Plan in some full runs and passes alone). PLAN-005 ended at 249 unit and 7 UI tests. PLAN-004 ended at 178 unit and 5 UI tests. PLAN-003 ended at 166 unit tests and PLAN-002 at 112. The baseline at `8da4ee3` was 89 tests, with 87 passing. They are in-memory containers plus `FixedAnchorClock` for the repository and coordinator tests, and pure inputs for the engine tests.

| Covered | Not covered |
|---|---|
| AvailabilityCalculator, PlannerEngine, CaptureInterpreter, ObservationEngine, NotificationPlanner, HistoryInsightQuery, Capture/Proposal/Suggestion coordinators, ScheduleRepository, completion undo, routine history, notification action router; **since PLAN-002:** StreakMath, PeriodicTask due logic, SeedData idempotency and backfills, schema migration from the v0 and init-commit fixtures, plus rollback to the pre-versioning container; **since PLAN-003:** notification scheduler and bridge against a fake center (reconciliation, snoozes, actions, delivery history, authorization), horizon and plan-driven planner rules; **since PLAN-004:** Today timeline progress, `TodayGlance`, `TodayFormat` duration wording, `WeightTrend` (including sparse weigh-ins), plus UI tests (launch on Today, complete and undo a checklist item, quick capture adds a block, tab switching, the reminders banner opening Notification settings); **since PLAN-005:** schema V2 migration and rollback from the v0, init and V1 fixtures, `SleepWindow` (midnight, late work, DST), stability rules and brief scenarios 1–6 and 14, status repository, Now actions, plus UI tests (set a status then undo, extend Now then undo); **since PLAN-006:** schema V3 migration from v0, init, V1 and V2 fixtures, the V1-bridge guard and Phase 3 rollback, goal domain (weeks, preferred times, revision, progress), `GoalPlanner`, goal repository and coordinator (week plans, apply and undo, Today offer, fitness goal, notes), Today's goal subtitle, "Not now" day keys, plus UI tests (create an interview goal and accept its week, finish a topic session, finish a mock interview and leave a note) | TodayComposer, WorkoutProgression, NutritionMath, SkincareRotation, SuggestionEngine on its own, GymDay, late-night reset. UI tests don't cover notification deep links (XCUITest can't deliver a notification response), house tasks, the weight chart or onboarding beyond Continue. |

These numbers were last run 2026-12-06 on `platform=iOS Simulator,name=iPhone 17,OS=26.5`.

## Validation expectations

- Follow `.claude/rules/testing-and-build.md` and the `verify` skill.
- Build into a DerivedData path outside the repo. `.derivedData/` has been untracked since PLAN-002, but keeping builds outside the repo is still preferred.
- Claim a build or test result only if the command actually ran.
