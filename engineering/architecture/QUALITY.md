# Quality Attributes and Engineering Constraints

**Status:** Verified baseline. Last verified 2026-12-06 at commit `8da4ee3`.
Labels: V = Verified · D = Documented · P = Proposed · U = Unknown.

## Constraints confirmed in code

| Constraint | Evidence | Label |
|---|---|---|
| Local-only: no network, sync, analytics or third-party SDKs | grep (see SYSTEM.md) | V |
| SwiftUI + SwiftData, iOS 17+, iPhone portrait | `project.yml` | V |
| XcodeGen spec in `project.yml` | file present, `xcodegen` installed | V |
| Reversibility: completions, captures, proposals and accepted suggestions can be undone | `UndoCoordinator`, undo methods in the store and coordinators, `rollbackJSON` | V |
| Calm notifications: quiet hours, a cap of 24 pending, low-priority tasks batched, gentler wording in late-night mode | `NotificationPlanner` | V |
| Dynamic Type through Lato `relativeTo:` scaling; Reduce Motion respected | `AnchorFont`, `AnchorMotion` | V |
| Accessibility identifiers (`AnchorAID`) for future UI tests | `docs/accessibility-qa.md`, used in the views | V/D |

## Quality goals and current state

| Goal | Current state | Label |
|---|---|---|
| **Data integrity**: routines and history must not disappear unexpectedly | Soft delete and event-sourced completions help. But there is no migration plan, a container failure calls `fatalError`, and save errors are swallowed. See PERSISTENCE.md "Migration risks". | V |
| **Predictable date behavior** | `AnchorClock` is injectable and used in the store and coordinators. Many sites bypass it with `Date()` / `Calendar.current`, so those paths cannot be tested with a fixed clock: PeriodicTask due logic, `DailyChecklistItem.isCompletedToday`, `GymDay.split`, `WorkoutProgression`, weight/skincare/workout writes, `SmartTodayList`, and the `NotificationScheduler` default. | V |
| **Time-zone and DST behavior** | Not analysed. | U |
| **Responsiveness** | Composers and engines are called from view code. No profiling has been done. | U |
| **Accessibility** | Manual QA script exists (`docs/accessibility-qa.md`). No automated checks. | D |
| **Privacy** | Holds today (see above). | V |
| **Testability** | The Domain layer is pure and well tested. See the gaps below. | V |

## Test inventory (V)

There are 13 XCTest files with about 89 `func test…` methods. They are in-memory containers plus `FixedAnchorClock` for the repository and coordinator tests, and pure inputs for the engine tests.

| Covered | Not covered |
|---|---|
| AvailabilityCalculator, PlannerEngine, CaptureInterpreter, ObservationEngine, NotificationPlanner, HistoryInsightQuery, Capture/Proposal/Suggestion coordinators, ScheduleRepository, completion undo, routine history, notification action router | StreakMath, TodayComposer, WorkoutProgression, NutritionMath, SkincareRotation, SuggestionEngine on its own, SeedData and its backfills, PeriodicTask due logic, GymDay, late-night reset. There is no UI test target. |

**Unknown:** whether these tests currently pass. They were not run for this baseline.

## Validation expectations

- Follow `.claude/rules/testing-and-build.md` and the `verify` skill.
- Build into a DerivedData path outside the repo. Do not build into `.derivedData/`, because it is tracked (TD-001).
- Claim a build or test result only if the command actually ran.
