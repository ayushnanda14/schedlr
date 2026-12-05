# PLAN-003: Phase 1 — Reliable, plan-driven notifications

- **Status:** Done (device check pending: user)
- **Created:** 2026-12-06
- **Approved:** 2026-12-06. The user replied "Approve as recommended". P1-A: background refresh yes. P1-B: set the time-sensitive level in code; add the entitlement only after D-03. P1-C: movement stays on, with suppression. P1-D: merge Phase 0 into `main` locally after the device check. **Today banner copy** approved 2026-12-06: the user replied "Yes, add banner" to the proposed copy "Reminders are off. Turn them on in Settings." Until then, Phase 1 builds on `phase-1-notifications`, branched from the Phase 0 tip.
- **Related:** PLAN-001 §2 hypotheses, §4 Phase 1; PLAN-002 (done); decisions D-02 and D-03 (open); TD-005 (NotificationScheduler clock); `docs/product-context.md` contracts 1–3; `docs/smart-scheduling.md` "Learning from notifications"

## Goal

Make reminders follow what is actually planned and what has already happened, keep them current even when the app isn't opened, and make acting on one change something. This addresses the main complaint: "the notifications weren't consistent and so wasn't i."

**Out of scope, moving to Phase 2:**
- "Still working", "meeting extended" and other status reports, because they need the status model.
- Sleep as a protected constraint.
- Re-planning the rest of the day from a notification.

Phase 1 makes reminders correct and actionable. Phase 2 makes them adaptive.

## Acceptance criteria

- [ ] Every verified defect in §"Current state" (D1–D9) is fixed, with a regression test where it can be tested.
- [ ] Timeline blocks get a start reminder. Gym reminders follow a planned exercise block when there is one, and are skipped once a workout has been logged that day.
- [ ] The pending set is made of one-shot requests within a rolling horizon. Nothing fires for a day the app already knows is irrelevant (away mode, skipped, already done).
- [ ] Every action on a reminder has an effect: it writes the matching completion, skip or snooze record, and reminders are re-planned, all without opening the app.
- [ ] The app tells the user when notifications are off or denied, and how to fix it.
- [ ] Reconciliation runs on launch, foreground, every write that affects reminders, every notification action and, if approved, background refresh.
- [ ] **No SwiftData schema change** in this phase. New tunables are constants, or are left for a later schema version.
- [ ] Scenario tests pass for: app terminated, device restarted (pending requests persist), permission revoked, and an action taken without opening the app (brief scenarios 7–10). These use the planner and router directly, and a fake for the notification center.
- [ ] Device check by you: a day of normal use with reminders.

## Current state (verified 2026-12-06 on `phase-0-safety-net`)

**What gets scheduled** (`Domain/NotificationPlanner.swift`):
- **Gym:** one **weekly repeating** request per gym weekday at the fixed `gymHour:gymMinute` (default 07:00), with the copy "… this morning" (`:62-93`).
- **Bedtime:** daily repeating at 22:30 (`:97-119`).
- **Periodic tasks:** one-shot, batched when more than one is due (`:123-198`).
- **Movement:** **15 weekly repeating requests**, 3 a day across 5 weekdays (`:217-246`).
- Capped at 24, with movement ranked lowest.
- **Timeline `TimeBlock`s get no reminders.** The planner never receives them.

**Verified defects:**

| # | Defect | Evidence | Effect on the user |
|---|---|---|---|
| D1 | Gym and bedtime **"Done" does nothing**. Only `.periodicTask` writes a completion. Other kinds just record an outcome. | `NotificationActionRouter.swift:42-48` | Tapping Done has no effect anywhere in the app. |
| D2 | Gym fires at a fixed hour on gym weekdays. It ignores the timeline, ignores whether a workout was already logged, and can't be skipped for one day. | `NotificationPlanner.swift:62-93`, `repeats: true` | Reminders arrive at the wrong time or for something already done, so you learn to ignore them. |
| D3 | Weekly repeating triggers keep firing until the next refresh, and refreshes only happen while the app runs. There is no background refresh. | `NotificationScheduler.swift:209-214`; no `BGTaskScheduler` | A changed mode, skipped day or finished task still pings you until the app is opened. |
| D4 | A snoozed reminder loses its kind, related IDs and actions. It is re-posted as category `viewable` with no `userInfo`, so the bridge treats it as `.periodicTask`. | `NotificationScheduler.swift:118-136`; `NotificationCenterBridge.swift:28,58` | You can't mark a snoozed reminder Done, and its outcome is recorded against the wrong kind. |
| D5 | Outcomes record `plannedFireAt` as the **time of the action**, not the time the reminder was planned for. | `NotificationActionRouter.swift:80` | Reminder history and learning data are wrong (Phase 6 depends on it). |
| D6 | "Delivered" is only recorded when the app is in the foreground (`willPresent`). | `NotificationCenterBridge.swift:14-20` | Most deliveries are never recorded, so you can't tell an ignored reminder from one that was never seen. |
| D7 | Add failures are swallowed (`try? await center.add`). Authorization is only requested when the status is `.notDetermined`. If it is denied, nothing is scheduled and **nothing in the UI says so**. | `NotificationScheduler.swift:186,228`; `NotificationSettingsView.swift` (no authorization status) | Reminders stop silently. |
| D8 | Movement reminders fire on fixed weekday times regardless of what you are doing (gym, a commitment block, away mode is handled). | `NotificationPlanner.swift:217-246` | Noise during real activities teaches you to ignore all reminders. |
| D9 | `refresh` computes `isDueTodayOrOverdue` and `isOverdue` with the real clock even when it is given `now`. | `NotificationScheduler.swift:88-92,168-172` (TD-005) | Can't be tested deterministically, and there are small inconsistencies around midnight. |

**Pieces this phase will reuse:**
- `TimeBlock` (start, end, locked, provenance) and `Activity.kind` (including `exercise`).
- `ActivityEventRepository.logActivityCompletion(item:)` and `completedTimeBlockIDs(on:)`.
- `LocalSwiftDataStore.logPeriodicTaskCompletion`.
- `WorkoutSession` (for "already trained today").
- `NotificationEvent`/`ActionEvent`, whose outcome `rawValue`s are strings, so new cases don't change the schema.
- `TodayComposer` timeline items.

## Impact

- **Direct:**
  - `Domain/NotificationPlanner.swift`, `Domain/NotificationPlanning.swift`: new kinds (`timeBlock`), actions, a horizon, suppression inputs.
  - `Services/NotificationScheduler.swift`: one-shot scheduling, reconciliation, delivered-history sync, authorization state.
  - `Services/NotificationActionRouter.swift`, `Services/NotificationCenterBridge.swift`: action effects, preserving metadata on snooze.
  - `Views/NotificationSettingsView.swift`: authorization status row.
  - Background refresh only if P1-A is approved: `AnchorApp.swift`, `project.yml`/Info.plist.
- **Indirect:** `TodayView`, `TasksView`, `WorkoutView` and the capture and schedule edit paths must call `refreshSoon` after writes that change what should be reminded. Most already do; the timeline edits need checking.
- **Persistence:** no schema change. New `NotificationOutcome` and `NotificationKind` cases are stored as strings in existing fields. Old rows keep decoding. Unknown raw values must decode to a safe default and must not crash.
- **Dates and time:** horizon and suppression logic take `now` and `calendar` explicitly (fixes D9). Quiet hours behave as before.
- **Notifications, permissions and privacy:** stays local. P1-A adds a background mode, and P1-B depends on an entitlement (D-03). Both are listed under "Decisions required".
- **Accessibility and UX states:** the authorization row has a denied/off state with an "Open Settings" button. Notification copy stays calm, with no guilt language (product principle 5).

## Options considered

### Scheduling model
- **A. Rolling horizon of one-shot requests (recommended).**
  - Gym, bedtime and block reminders are planned as one-shots for the next **7 days**. Movement is planned for the next 2 days.
  - Each one is suppressed when the planner knows it is irrelevant: away mode, already done, skipped, or inside a busy block.
  - Reconcile on every opportunity. Raise the cap from 24 to 48, still under the iOS limit of 64 pending requests.
  - **Trade-off:** if the app isn't opened and background refresh doesn't run for 7 days, reminders run out. That's better than wrong reminders, and background refresh makes it unlikely.
- **B. Keep weekly repeating requests and add suppression.** Rejected: iOS can't skip one occurrence of a repeating request, so D2 and D3 can't be fixed this way.

### Gym reminders
- **A. Plan-driven, with fallback (recommended).**
  - If today's timeline has an **exercise** block, remind 10 minutes before it starts.
  - Otherwise, on a gym weekday, remind at `gymHour`.
  - Skip the day if a `WorkoutSession` with at least one set is already logged, if mode is away, or if you chose **Skip today**.
  - The copy no longer assumes morning.
- **B. Auto-create gym blocks in the timeline.** Rejected for Phase 1: it changes the data the user sees and belongs with Phase 2/4 recurrence.

### Actions (no app launch unless noted)

| Kind | Actions | Effect |
|---|---|---|
| Gym | **Start** (opens the app on the Workout tab), **+15 min**, **Skip today** | Start creates or opens today's session. +15 is a snooze that keeps the actions. Skip records a skip and removes today's gym reminders. |
| Timeline block start | **Done**, **+15 min**, **Skip** | Done uses `logActivityCompletion`. Skip records a skip outcome. Both reconcile reminders. |
| Periodic task | **Done**, **Snooze**, View | As today, but the snooze keeps its metadata. |
| Bedtime | **Winding down**, **+15 min** | Records an acknowledgement. There is no sleep model yet; that comes in Phase 2. |
| Movement and the task batch | Snooze, View | Unchanged, plus suppression. |

"Done" on gym is removed (D1), because "Start" and logging a workout already cover it.

### Testing the scheduler
- **A. Use a small `NotificationCenterClient` protocol, with a `UNUserNotificationCenter` adapter and an in-memory fake (recommended).** It covers add, remove, pending, delivered and authorization status. The rule against needless protocols allows this, because without it the reconciliation and scenario tests can't run in XCTest.
- **B. Test only the pure planner.** Rejected: D3, D4, D6 and D7 live in the scheduler and bridge.

## Decisions required

| ID | Decision | Recommendation | Blocks |
|---|---|---|---|
| P1-A | Add **background app refresh** (`BGAppRefreshTask`): a `UIBackgroundModes: fetch` entry and a permitted identifier in Info.plist via `project.yml`. iOS runs it when it decides to. It is never guaranteed. | **Yes.** It's the only way to reconcile without the app being opened. It is local only: it wakes the app briefly and makes no network calls. | Step 6 |
| P1-B | **Time-sensitive** interruption level for gym and block-start reminders. Without the entitlement, iOS treats them as normal. Adding the entitlement changes capabilities and needs the account type (D-03). | Set the level in code now, since it does no harm without the entitlement. Add the entitlement only after you confirm D-03. | Step 7 (optional) |
| P1-C | Movement reminders: keep the current default (on) with the new suppression, or switch the default to off | Keep it on, suppress during busy blocks and away mode, and review after a week of use. | Step 4 |
| P1-D | Branch handling, since there are no PRs: merge `phase-0-safety-net` into `main` locally after your device check, and branch Phase 1 from there | Yes. Commits stay local, and pushing is your call. | Start of implementation |

D-02 (iOS 26 target) is **not** needed for Phase 1. Everything here works on iOS 17.

## Implementation steps

1. **Testability seam and fixes D4, D5, D9.**
   - Add the `NotificationCenterClient` protocol, its adapter and a fake.
   - Snoozes keep `kind`, related IDs, category and the original `plannedAt`, carried in `userInfo`.
   - Outcomes use the real planned time.
   - Unknown kinds decode safely.
   - `refresh` passes `now:`/`calendar:` through.
   - Regression tests for each.
2. **Visible authorization and failures (D7).**
   - Log add, remove and authorization failures with `AnchorLog` (category `notifications`).
   - Expose the authorization state.
   - Add a status row to `NotificationSettingsView`, plus a calm one-line banner on Today when reminders are off. Banner copy needs your OK before it ships.
3. **Rolling horizon (D3).**
   - The planner emits one-shot requests for the horizon and drops `repeats`.
   - Use stable identifiers per occurrence: `anchor.<kind>.<key>.<yyyyMMdd>`.
   - Reconciliation diffs pending against planned (remove stale, add missing, leave unchanged ones alone).
   - Raise the cap to 48 as a constant.
   - Migration: the first refresh removes the old weekly identifiers.
4. **Plan-driven gym, block reminders and suppression (D2, D8).**
   - Planner inputs: today's and upcoming timeline blocks (from the store, already filtered for completion), workout logged today, skips, mode.
   - Gym follows the exercise block or the fallback.
   - Block-start reminders fire 10 minutes before (constant) for blocks that aren't completed or skipped.
   - Movement is suppressed inside commitment, exercise and task blocks.
5. **Actions with effects (D1).**
   - New categories and actions per the table.
   - Router effects: Start opens the Workout tab via a deep-link flag, Skip, block Done, +15.
   - Every action ends with reconciliation.
   - Tests for each action path, without UI.
6. **Delivery history and background refresh (D6, P1-A).**
   - On each reconcile, read `deliveredNotifications` and record any missing `.delivered` outcomes (de-duplicated by request ID).
   - If P1-A is approved, register a `BGAppRefreshTask` that reconciles and reschedules itself.
7. **Time-sensitive level (P1-B).** Set the interruption level in code. Add the entitlement only after D-03.
8. **Close.**
   - Full test run.
   - `reviewer` agent pass.
   - Update `DATA_FLOWS.md` §9, `MODULES.md` and the debt items.
   - Change record.
   - **Device check by you:** schedule a gym block, use Skip and Start from the lock screen, deny and re-enable permission, leave the app closed for a day.

## Validation

- Planner unit tests:
  - horizon and identifier stability
  - suppression for away, already trained, skipped and inside a block
  - exercise-block vs fallback gym time
  - quiet hours
  - cap ordering
- Scheduler and bridge tests with the fake center:
  - reconciliation diff
  - snooze metadata round-trip (D4)
  - planned time recorded (D5)
  - delivered sync without duplicates (D6)
  - denied permission yields the "off" state and no adds (D7)
  - action without launching the app (scenario 10)
  - requests persisted after the app is terminated (scenario 7, which means the fake's pending set survives a new scheduler instance)
- Full suite on `iPhone 17, OS=26.5`. Same command as PLAN-002.
- **Can't be verified in a simulator:** real delivery timing, background refresh scheduling, lock-screen actions on device, the effect of Focus. All of this is in the device check.

## Risks and rollback

| Risk | Mitigation |
|---|---|
| Reminders run out if the app isn't opened for over 7 days and background refresh never runs | 7-day horizon; background refresh (P1-A); the authorization and status row shows the next scheduled reminder |
| Identifier change leaves old weekly repeats firing as duplicates | Step 3 removes every planner-owned identifier that isn't in the new plan, including the legacy formats. Covered by a test. |
| New `NotificationOutcome`/`NotificationKind` raw values read by an older build | Verified: older builds already decode unknown values with fallbacks (`NotificationOutcomes.swift:21,26,75`). That avoids a crash, but they would show as the wrong kind in history. Rolling back is safe, though history is approximate for those rows. |
| More reminder types mean more noise | Suppression rules, the cap, block reminders only for blocks you created, and movement reviewed after a week (P1-C) |
| `+15` snoozes pile up | One active snooze per original request ID. A new one replaces the old. |

## Progress log

- **Step 1 (2026-12-06):**
  - Added `NotificationCenterClient` (`Services/NotificationCenterClient.swift`). `SystemNotificationCenter` is the `UNUserNotificationCenter` adapter, and `AnchorTests/FakeNotificationCenter.swift` is the in-memory fake. The scheduler and bridge take the client as a parameter, with the system center as the default.
  - New domain types in `NotificationPlanning.swift`:
    - `NotificationPayload` carries kind, reason, related IDs, planned time and category in `userInfo`.
    - `ScheduledNotification` is a request value that doesn't depend on UserNotifications types.
    - `NotificationKind.unknown`, with a lenient `init(decoding:)`. `NotificationEvent.kind` now falls back to `.unknown` instead of `.periodicTask`.
  - **D4 fixed.** A snooze keeps its kind, related IDs, category and original planned time. Its identifier is `anchor.snooze.<original id>`, so snoozing again replaces the earlier snooze rather than stacking.
  - **D5 fixed.** Outcomes record the payload's planned time. For requests from older builds, which carry no planned time, they fall back to the delivery time.
  - **Unknown kinds:** Done on an unknown kind records "opened" and writes no completion.
  - **D9 fixed.** `refresh(context:)` and `refresh(profile:…)` take `now:` and `calendar:`. Task due state is computed with them through `NotificationScheduler.taskReminder`.
  - The bridge's response handling moved into `handle(actionIdentifier:delivered:now:calendar:)` so it can be tested.
  - **New finding, D10 (verified):** bedtime was planned as a "daily" repeat, but the old `add` built weekly trigger components (`weekday`, `hour`, `minute`) for every repeating item. Bedtime therefore fired once a week, on the weekday of its first fire date. Step 1 keeps the behavior the same; step 3's one-shot horizon fixes it.
  - New `NotificationSchedulerTests` has 11 tests. The router snooze test was updated for the new result shape.
  - Full run: **123 tests, 1 skipped, 2 failed**. The failures are only the known TD-012 `CaptureInterpreterTests` cases. No new warnings in the changed files.
- **Step 2 (2026-12-06):**
  - New `AnchorLog.notifications` category. Add, snooze-add and authorization failures are logged with operation, kind and error code only. A refresh skipped because permission is denied is logged as a notice.
  - `NotificationStatus` (on / not asked yet / denied in Settings / all reminder types off, plus the next reminder time) is computed by `NotificationScheduler.status(context:)`.
  - `NotificationSettingsView` has a new **Status** section:
    - It shows the status and the next reminder.
    - When permission is denied, it offers **Open iOS Settings**.
    - When permission hasn't been asked yet, it offers **Allow reminders**.
    - It reloads on appear, when the app returns to the foreground, and after each setting change.
  - **D7 fixed** in Settings. **The Today banner is not built yet**: its copy is waiting for your OK.
  - 5 new tests:
    - denied permission adds nothing
    - the permission prompt appears only once
    - an add failure doesn't stop the refresh
    - next reminder and all-off status
    - past and other apps' requests are ignored
  - Full run: **128 tests, 1 skipped, 2 failed**. The failures are only TD-012.
  - Not checked visually: the Status section with Dynamic Type and in dark mode. That's part of the device check.
- **Step 3 (2026-12-06):**
  - **Scheduling:** the planner emits one-shot requests only. `repeats` and `ScheduledNotification.repeatsWeekly` are gone, and the adapter always uses dated triggers.
  - **Horizon:**
    - Gym, bedtime and tasks are planned 7 days ahead; movement 2 days.
    - Bedtime is planned every night (**D10 fixed**). Late-night copy applies only tonight.
    - A task not yet due gets one reminder on its due morning if that falls in the horizon. Tasks firing on the same morning are batched.
  - **Identifiers:** `anchor.<kind>.<key>.<yyyyMMdd>`:
    - `gym.day`
    - `bedtime.night`
    - `task.<reminderKey>`
    - `task.batch`
    - `movement.<hhmm>`
  - **Reconciliation:** `NotificationPlanner.reconcile(pending:planned:)` replaces `staleIdentifiers`.
    - It removes planner-owned requests that aren't in the plan, including the old weekly identifiers.
    - It adds new requests, and replaces changed ones by matching on time to the minute, title, body, thread and payload.
    - Unchanged requests, snoozes and other apps' requests are left alone.
  - **Cap:** `NotificationPlanner.pendingCap` = 48. Movement is dropped first, then later reminders. The stored `NotificationPreferences.maxPendingRequests` is now unused. It is kept because removing it needs a schema version (comment added; see TD in step 8).
  - **D3 fixed** for everything the app knows at refresh time. Reminders now update whenever the app reconciles; step 6 adds background reconciliation.
  - **Tests:** 11 new planner and scheduler tests: horizon, every-night bedtime, late-night today only, task on its due morning or outside the horizon, ID stability, reconcile (unchanged, legacy removal, replace), second refresh adds nothing (scenario 7), and disabling keeps snoozes. Existing tests updated for the horizon: the cap test now uses `limit:`, the batched movement count is 6, and gym weekdays were moved off the already-passed Thursday.
  - Full run: **139 tests, 1 skipped, 2 failed**. The failures are only TD-012.
- **Step 4 (2026-12-06):**
  - **Planner inputs:** new `TimelineBlockReminder` (role: exercise, sleep, busy or buffer; `isDone`) and `gymSuppressedDays`. Both are passed through `NotificationPlanner.plan`, and the scheduler builds them from the store:
    - `NotificationScheduler.timelineBlocks(in:context:skipEvents:)` titles blocks the same way Today does. A block counts as done if it was completed, skipped from a reminder, or its task is closed.
    - `gymSuppressedDays` covers days with a workout that has at least one live set, plus days with a gym reminder the user skipped.
    - New `NotificationKind.timeBlock`, and new outcomes `.skipped` and `.started` (string-backed, no schema change).
  - **Gym (D2 fixed):**
    - At most one reminder per day, 10 minutes before that day's first open exercise block, otherwise at `gymHour` on gym weekdays.
    - Nothing on days that were trained, skipped, or have a completed or skipped exercise block.
    - Block-based reminders aren't moved by quiet hours. The fallback copy is now "<split> is on today's plan."
  - **Block reminders:** 10 minutes before each open busy block (commitment or task) in the horizon. These are sent in every mode, Away included, because the user planned them, and quiet hours don't move them. Buffers get none. Sleep blocks get none because bedtime covers them. Exercise blocks drive the gym reminder instead. The category stays `viewable` until step 5.
  - **Movement (D8 fixed):** no break inside any non-buffer block.
  - **Refresh triggers:** schedule writes (`saveScheduleChanges`), activity completion, correction and undo, and a logged set now call `refreshSoon`. `refreshSoon` now waits 300 ms and merges a burst into one refresh, and it keeps the container alive until it runs.
    - The first test run crashed: a test's container was released before its fire-and-forget refresh ran. The cause predates this change, but the new triggers exposed it, and the fix above removes it.
  - **Decisions applied, flagged for review:**
    - Block reminders have no toggle of their own, because a stored toggle needs a schema version. They're on whenever any reminder type is on.
    - Block reminders still fire in Away mode.
    - Day exceptions are not used as reminder inputs yet.
  - **Tests:** 9 new: gym follows the exercise block, the block replaces the fallback, fallback copy, trained/skipped/completed days, which blocks get reminders, movement suppression, store mapping of blocks, gym suppression from sets and skips, and a block reminder end to end.
  - Full run: **148 tests, 1 skipped, 2 failed**. The failures are only TD-012. No restarts.
- **Step 5 (2026-12-06):**
  - **Categories:** new `anchor.gym` (Start, +15 min, Skip), `anchor.block` (Done, +15 min, Skip) and `anchor.bedtime` (Winding down, +15 min). `actionable` (periodic task, and requests from earlier builds) and `viewable` are unchanged. Only View and Start open the app.
  - **Router effects (D1 fixed):**
    - **Skip** records a `.skipped` outcome. The next refresh drops the rest of today's gym reminders, or that block's reminder.
    - **Block Done** writes the same `logActivityCompletion` as Today.
    - **Start** records `.started` and returns `.openWorkout`.
    - **Winding down** records `.completed` only.
    - **+15** is a 15-minute snooze that keeps the reminder's category and actions. Bedtime snoozes ignore quiet hours; others are delayed out of them as before.
    - Every action ends in a reconcile, through the bridge.
  - **Deep link:** new `DeepLinkInbox` (`@Observable`). `AnchorApp` owns it and passes it to the bridge and the environment. `ContentView` switches to the Workout tab on appear and on change, so a cold launch from Start also works.
  - **Deviation from the plan text:** Start opens the Workout tab but does **not** create an empty `WorkoutSession`. An empty session would show in history and wouldn't count as training. The session is still created when the first set is logged.
  - **Tests:** 7 new: category action sets, gym Skip, gym Start (deep link and outcome), block Done without opening the app (scenario 10), block Skip surviving a re-plan, +15 on bedtime and on a block, and Winding down. The step 1 category assertion was updated to `anchor.gym`.
  - Full run: **155 tests, 1 skipped, 2 failed**. The failures are only TD-012. No restarts.
- **Step 6 (2026-12-06):**
  - **Delivery history (D6 fixed):** each `refresh(context:)` reads `deliveredNotifications()` and records a missing `.delivered` outcome for each Anchor request. It is de-duplicated by identifier and planned minute through `NotificationScheduler.recordDeliveryIfMissing`.
    - The foreground `willPresent` path and every action handled by the bridge use the same function, so a reminder acted on from the lock screen is also recorded as delivered.
    - Limitation: notifications the user cleared before any refresh or action leave no trace. iOS gives no callback for those.
  - **Background refresh (P1-A):**
    - `project.yml` adds `UIBackgroundModes: [fetch]` and `BGTaskSchedulerPermittedIdentifiers: [com.ayushnanda.Anchor.refresh]`, and xcodegen regenerated `Info.plist`. Verified in the built app's Info.plist.
    - New `BackgroundRefresh` uses SwiftUI's `.backgroundTask(.appRefresh)` on the scene. It reschedules itself, then reconciles. The earliest next run is 6 hours later, and it is submitted whenever the app goes to the background.
    - No entitlement or signing change; the signing team was restored after regeneration.
  - **Tests:** 3 new: delivered once across refreshes (other apps' requests ignored), no duplicate from foreground plus sync, an action records the delivery. Four earlier tests now filter out `.delivered` events.
  - Full run: **158 tests, 1 skipped, 2 failed**. The failures are only TD-012.
  - Can't be verified in the simulator: whether and when iOS runs the refresh. That's part of the device check (leave the app closed for a day).
- **Step 7 (2026-12-06):** `NotificationKind.isTimeSensitive` is true for gym and timeBlock. The adapter sets `interruptionLevel = .timeSensitive` for those and `.active` for the rest. No entitlement and no capability change (P1-B), so until D-03 is decided iOS delivers these as normal. 1 new test. Full run: **159 tests, 1 skipped, 2 failed**. The failures are only TD-012.
- **Step 8 (2026-12-06):** independent `reviewer` pass over `36bc16a..fa3c499`. It found no Critical issues, 2 High, 4 Medium and 4 Low. Fixed (with regression tests unless noted):
  - **H1:** a gym day with an exercise block whose reminder time had passed fell back to `gymHour`, causing a second ping mid-workout. Now the block decides, and there's no fallback.
  - **H2:** overlapping refreshes (scene active, settings ticks, actions, background) could interleave and leave a stale request. `refresh(context:)` now runs one at a time. The test checks that the latest settings win; whether it fails without the fix was **not** confirmed.
  - **M3:** store writes in unit tests started real refreshes against the system center. `refreshSoon` is now off in the XCTest host (`automaticRefreshEnabled`), and tests call `refresh` with the fake.
  - **M4:** snoozes now go away once their reason has gone: a gym day trained or skipped, a block done or skipped, a task no longer due (`NotificationPlanner.staleSnoozes`).
  - **M5:** snoozes of block reminders and of block-based gym reminders are no longer pushed out of quiet hours.
  - **M6:** D7 is marked **partial** below, because the Today banner isn't built.
  - **L8:** the block horizon uses calendar days, so it's DST-safe (no test).
  - **L10:** background refresh never asks for permission.
  - **Deferred to TD-015:** L7 (a training day near midnight is attributed to the wrong day) and L9 (a second delivery of the same snooze isn't recorded).
  - Docs updated: `DATA_FLOWS.md` §9, `MODULES.md`, `SYSTEM.md`, `QUALITY.md`, debt TD-005, TD-013, TD-014 and TD-015, the change record, and `CHANGELOG`.
  - Full run: **165 tests, 1 skipped, 2 failed**. The failures are only TD-012. No restarts.
- **Banner (2026-12-06, after approval):**
  - New `RemindersOffBanner` on Today, below the header. Copy as approved. It shows only when `NotificationStatus.needsAttention`, meaning iOS permission is denied or not yet asked. All reminder types turned off by the user gets no banner.
  - Tapping it pushes `NotificationSettingsView` inside Today's navigation stack. The status reloads on appear and when the app becomes active.
  - 1 new test. Full run: **166 tests, 1 skipped, 2 failed**. The failures are only TD-012.
  - Simulator check (iPhone 17, iOS 26.5, fresh install):
    - The banner shows on first launch behind the iOS permission prompt, because status is "not asked yet".
    - After Don't Allow it stays.
    - Tapping it opens Notifications, showing "Reminders are off in iOS Settings" with Open iOS Settings.
  - Not checked: Dynamic Type sizes and dark mode.

## Outcome

- **Defects:**
  - D1–D6, D8, D9 and D10 are fixed, each with regression tests.
  - D7 is fixed. Status, failures and the fix actions are visible in Settings → Notifications and in the log, and Today shows a calm banner when iOS blocks reminders.
- **Acceptance criteria:**
  - Timeline and gym rules: met.
  - One-shot rolling horizon: met.
  - Every action has an effect without opening the app: met, except Start, which opens the app by design.
  - App tells the user when reminders are off: met, in Settings and in the Today banner.
  - Reconciliation triggers, including background refresh: met.
  - No schema change: met.
  - Scenario tests 7–10 with the fake center: met.
  - **Device check: pending, by you.** The steps are in `engineering/changes/2026-12-06-phase-1-notifications.md`.
- **Deviations:**
  - Start doesn't create an empty workout session.
  - Block reminders have no toggle (TD-014) and fire in Away mode.
  - Day exceptions are not used as inputs.
  - Old `maxPendingRequests` is unused (TD-013).
- **Tests:** 112 (start of phase) → 166. The 2 TD-012 failures are pre-existing and unchanged.
