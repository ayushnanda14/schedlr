# Change: A forgotten status ends at wind-down (TD-018)

- **Date:** 2026-12-07
- **Commit / PR:** one commit on local `main`. There's no PR, by your choice, and it hasn't been pushed.
- **Status:** Implemented
- **Decision:** yours, 2026-12-07: "TD-018: end it at wind-down with undo".
- **Related ADRs:** none. No schema change.

## Why

A status left open, such as forgetting to end "Working", stayed busy until the current time. Each refresh then moved tonight's protected sleep later.

## What changed

- **Rule (`ForgottenStatus.endAt`):** an open status that occupies time, has an estimate and started before its night's usual wind-down ends at the later of two times: its estimate, or that wind-down. It ends once that time has passed.
  - A status started after wind-down, or after midnight, which counts toward the night before, is left to the "Still going?" check-in.
  - Ending at the usual wind-down never moves bedtime.
  - A status you planned to run past wind-down ends at its own estimate.
  - Statuses with no estimate (Break, for example) are left alone.
- **Where it runs:** at the start of every reminder refresh (the background one included), and when Today opens or becomes active.
- **Notice and Undo:** Today shows "Ended Working at 21:45" once, with Undo. Undo reopens the status and leaves it open from then on, and the "Still going?" check-in still applies.
- **SideStore:** `scripts/build-sidestore-ipa.sh` builds an unsigned Release IPA into `build/`, which is git-ignored. Signing is switched off only on the command line, so the project's signing settings don't change. The README has the setup steps.

## Validation

- Tests in `StatusRepositoryTests`: ending at wind-down, the notice shown once, Undo keeping the status open, a status planned past wind-down, no estimate, and the pure rule. All pass, along with `NotificationSchedulerTests` and `SleepWindowTests`.
- The IPA builds. Its Info.plist keeps the bundle ID, the AlarmKit usage text and background refresh.
- Full suite: 425 tests. 424 passed, 0 failed, 1 skipped (the fixture generator).
- One reviewer pass (sonnet). Changes made after it:
  - Statuses started after wind-down are left to the check-in.
  - A status started after midnight counts toward the night before.
  - Reopening a status with Undo keeps it open.
  - The notice never replaces another pending Undo.
  - The build script fails on a failed build.
- After those changes, `StatusRepositoryTests` and `NotificationSchedulerTests` (66) pass, and the IPA builds.

## Data and compatibility

- No schema change.
- Two UserDefaults keys: `anchor.status.autoEndedPending` and `anchor.status.autoEndKept` (at most 20 ids).
- It writes `endedAt` on the status, the same field ending a status by hand writes.
