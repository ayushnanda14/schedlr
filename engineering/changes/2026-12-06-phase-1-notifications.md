# Change: Phase 1 — Reliable, plan-driven notifications

- **Date:** 2026-12-06
- **Commit / PR:** branch `phase-1-notifications`, commits `5ba5ae9` … (see `git log 36bc16a..phase-1-notifications`). No PR, by your choice.
- **Status:** Implemented. Your device check is still pending.
- **Related task:** PLAN-003 (Phase 1 of PLAN-001)
- **Related ADRs:** ADR-001 (no schema change in this phase, so no new version)

## Why

Your main complaint was that "the notifications weren't consistent". The verified causes were:
- Weekly repeating reminders that ignored the day's plan and kept firing until the app was opened.
- Actions that did nothing.
- Snoozes that lost what they were for.
- No record of most deliveries.
- No sign in the app when permission was off.

## What changed

- **Scheduling:** one-shot reminders over a rolling 7-day horizon (movement: 2 days), with stable per-day identifiers. Each refresh reconciles pending requests against the plan. Old weekly requests are removed on the first refresh. The cap is 48.
- **Plan-driven:**
  - Gym follows the day's exercise block, otherwise the gym hour on gym weekdays. Days already trained or skipped get nothing.
  - Timeline blocks get a reminder 10 minutes before they start.
  - Movement breaks don't fire during a planned block.
  - Bedtime now fires every night. Before, it fired once a week (D10).
- **Actions with effects:**
  - Gym: Start opens Workout, Skip, +15.
  - Block: Done marks it complete, Skip, +15.
  - Bedtime: Winding down, +15.
  - Snoozes keep their actions and what they were for.
  - Outcomes record the planned time.
- **Visibility:** Settings → Notifications shows whether reminders are on, not set up, or off in iOS Settings, and when the next one is. It offers Open iOS Settings or Allow reminders. Failures are logged on the device (`AnchorLog.notifications`).
- **Delivery history:** deliveries are recorded even when the app wasn't open, read from Notification Center at the next refresh.
- **Background refresh:** a `BGAppRefreshTask` reconciles reminders when iOS allows. It is local only.
- **Time-sensitive:** gym and block reminders request the time-sensitive level. iOS won't honour it until the capability is added (D-03).
- **Testability:** `NotificationCenterClient` seam plus an in-memory fake, so the scheduler and bridge are covered by unit tests.

## Impact

- **Views:**
  - `NotificationSettingsView` has a new Status section.
  - `ContentView` consumes `DeepLinkInbox`.
  - `RootView` schedules background refresh when the app goes to the background.
  - Today shows "Reminders are off. Turn them on in Settings." when iOS permission is denied or not yet asked. You approved this copy. Tapping it opens Notifications settings.
- **Models / persistence:** no `@Model` changes. New raw values go into existing string fields: kind `timeBlock`/`unknown` and outcome `skipped`/`started`. Older builds read them through their existing fallbacks. `maxPendingRequests` is now unused (TD-013).
- **Services:**
  - New: `NotificationCenterClient`, `BackgroundRefresh`, `DeepLinkInbox`.
  - Rewritten: `NotificationScheduler`, `NotificationActionRouter`, `NotificationCenterBridge` and `NotificationPlanner`.
  - Schedule, activity and set writes now refresh reminders. `refreshSoon` merges bursts of calls.
- **Navigation / app lifecycle:** gym Start opens the app on the Workout tab.
- **Platform permissions / background behavior:** `UIBackgroundModes: fetch` and `BGTaskSchedulerPermittedIdentifiers` in Info.plist, via `project.yml` (approved as P1-A). No entitlements. Signing team unchanged.

## Decisions

PLAN-003 P1-A…P1-D, approved as recommended. Choices made during implementation and flagged for your review:
- Block reminders have no toggle (TD-014) and still fire in Away mode.
- Start doesn't create an empty workout session.
- Day exceptions are not used as reminder inputs yet.

## Validation

- Per-step results are in PLAN-003's progress log.
- Final: **166 tests, 1 skipped, 2 failed**. The failures are the same pre-existing TD-012 `CaptureInterpreterTests` cases as before. The phase started at 112 tests.
- The `reviewer` agent found no Critical issues. Both High issues and all four Medium issues are fixed, along with two of the four Low issues. The other two Low issues are logged as TD-015.

- Command: `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath <outside repo>`
- **Not run (device check, by you):**
  1. Plan a gym block and another block for today, then confirm the 10-minute reminders arrive.
  2. Use Skip and Start from the lock screen, and Done on a block.
  3. Deny permission, check Settings → Notifications, then re-enable it.
  4. Leave the app closed for a day and confirm reminders keep coming.
  5. Check that the old weekly reminders are gone after the first launch.
  6. Check the Status section with large text and in dark mode.

## Risks and follow-up

- If the app isn't opened for 7 days and iOS never runs the background refresh, reminders run out. The Status section shows the next reminder.
- TD-013 and TD-014 wait for the next schema version. TD-015 covers wrong-day attribution near midnight and undercounted repeat snooze deliveries.
- D-03 (developer account) is still open, so the time-sensitive capability isn't added yet.
