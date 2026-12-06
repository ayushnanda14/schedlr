# Change: Phase 3 — Status, interruptions and sleep-protected replanning

- **Date:** 2026-12-06
- **Commit / PR:** branch `phase-3-status-sleep`, commits `437477b` … (see `git log main..phase-3-status-sleep`). No PR, by your choice.
- **Status:** Implemented. Your device check is still pending.
- **Related task:** PLAN-005 (Phase 3 of PLAN-001, amendment 1)
- **Related ADRs:** ADR-001. V2 follows its rules; the amendment records the V1 bridge.

## Why

When the day doesn't go to plan, Anchor should say what to do now and protect sleep instead of the original timetable. Before this phase the planner worked inside a fixed 6:00–23:00 day, deferred items to the same clock time tomorrow, and knew nothing about what you were actually doing.

## What changed

- **Schema V2** (ADR-001):
  - V1 is frozen as nested copies.
  - V2 adds `StatusEvent`, `SleepSchedule` and `NotificationPreferences.blockRemindersEnabled`, through one lightweight stage.
  - `AnchorStoreOpener` opens very old stores through a V1 bridge first.
  - Migration and rollback tests from three fixtures.
- **Sleep schedule:**
  - Bedtime, wake time, minimum sleep, wind-down and maximum late shift, edited in Settings → Sleep.
  - Seeded once from the old bedtime reminder setting.
  - The bedtime reminder now fires at the start of wind-down.
  - `SleepWindow` moves bedtime after late work, then wake time, never below minimum sleep.
- **Planner:**
  - Plans from wake to wind-down.
  - Defers to the first free slot tomorrow after wake.
  - Reports what doesn't fit.
  - Ignores shifts under 15 minutes, and doesn't move an item twice for one trigger.
  - Proposals are still confirmation only (P3-B).
- **Status** (Now's status line → sheet):
  - Working, meeting, studying, exercising, travelling, unavailable, running late, break or a custom status.
  - An "until about?" estimate, where Not sure is an hour followed by a check-in.
  - Occupying statuses are busy time for the planner.
  - Exercising against a planned workout marks it done.
- **Now actions** (Adjust menu):
  - Add 15 or 30 min, Pause / Resume, and Done for now.
  - Offers you can tap: add the paused time, or plan the rest at least 30 minutes later.
  - Every action can be undone.
- **Today:** a wind-down row in Later. Status and Now actions refresh the proposal.
- **Tests:** unit tests went from 178 to 249 and UI tests from 5 to 7. A Debug-only `-ui-testing-current-block` launch adds a task in progress for UI tests.

## Data, privacy and platform

- **Persistence:** two new models and one defaulted field, all lightweight. Existing data opens unchanged (fixture tests).
  - Rollback to a Phase 0–2 build keeps every V1 record but loses statuses and the sleep schedule.
  - **Back up the device before the first launch of this build.**
- **Privacy:** statuses are local personal data like everything else. No network, no new permissions, no new background modes.
- **Notifications:** the bedtime reminder time is now derived (bedtime − wind-down). `NotificationPreferences.bedtimeHour/Minute` are unused after seeding (TD-016).

## Validation

- `xcodebuild test`, scheme `Anchor`, iPhone 17 / iOS 26.5: 256 tests (249 unit, 7 UI). 253 passed, 1 skipped (fixture generator), 2 failed (TD-012 `CaptureInterpreterTests`, known).
- Reviewer agent on the M2 diff: one high and four medium findings fixed with tests; finding 5 settled by your decision: a status that continues the item in Now (Working, Studying, Exercising) keeps it in place.
- Simulator, in-memory launch: the status flow, Now actions and offers, the wind-down row, AX5, and light and dark modes (gallery 01–13).
- **Not verified:**
  - A real store opening V2 on your device.
  - VoiceOver run end to end.
  - A real day of status use, and a late-work evening.

## Follow-ups

- Device check (PLAN-005 Validation): a normal day with the status control, plus one late-work evening.
- TD-016 and TD-013 dead fields in the next schema version. TD-017 notice and onboarding layout at AX5.
