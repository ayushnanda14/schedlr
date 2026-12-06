# PLAN-007: Phase 5a — Local morning briefing and wake alarm

- **Status:** Implemented (M1 and M2); merged to local `main` 2026-12-06 by fast-forward, at your request ("Merge to main"). Your device check (S-3) is pending
- **Created:** 2026-12-06
- **Approved:** 2026-12-06, by you: "Approve, start M1" (P5-A…P5-F as recorded in the decision table). Branch `phase-5a-briefing` from local `main`.
- **Related:**
  - PLAN-001 Phase 5. On 2026-12-06 you chose to split it: "Local briefing first". This plan is the iPhone-only part.
  - Teams, the Windows companion and pushes wait for spikes S-1 and S-2 and for decisions D-01 and D-03. They are not in this plan.
  - Brief: "Morning Briefing and Alarm", scenario 13, and success criterion 8 ("useful rather than noisy"), in `design_conversation.txt`.
  - ADR-001: only if P5-E chooses a schema change.
  - PLAN-005: sleep window and late-work shift. PLAN-006: goals.
  - PLAN-003: notification planner and reconciliation.

## Goal

When you wake up, Anchor tells you in one screen what today holds, from data already on the phone:
- how the night went against your sleep plan;
- your first commitment and the fixed ones;
- goal sessions;
- deadlines;
- house tasks that are due;
- whether it's a gym day.

It arrives as a morning notification and, by default, as a real **alarm** through AlarmKit, once you have allowed it. Nothing leaves the device. No Teams content appears. The screen doesn't mention Teams or show a placeholder for it.

## Acceptance criteria

- [ ] **`MorningBriefing`, a pure Domain composer**, builds the briefing for a given morning from the plan, goals, periodic tasks, the gym schedule and the sleep window.
  - Each item has a kind and a reason.
  - Items are capped and ordered by urgency (P5-A).
  - An empty day gives a short, calm briefing, not an empty screen.
  - It is tested with a fixed clock, including brief scenario 13 (many events), a late-work night, Away mode and an empty day.
- [ ] **Briefing screen.** Today shows a Morning section until you dismiss it or until midday (P5-D). A full briefing opens from the notification or the alarm. It uses kit components only.
- [ ] **Morning notification.**
  - One local notification at briefing time (P5-C).
  - Part of the existing reconciliation, so it respects the pending cap and permissions. Quiet hours don't move it (it follows your wake, like bedtime; see step 4).
  - Its body is a one-line summary computed when it is scheduled. The screen is always computed fresh.
  - Tapping it opens the briefing.
- [ ] **Wake alarm, on by default (P5-B).** Exception: an existing install where every other reminder type was off starts with the briefing and the alarm off (your decision 2026-12-06).
  - The permission is asked through a one-time card in Today, after the update: "Wake with an alarm at 7:00? Allow / Not now". A new install gets the same step at the end of setup. Allow shows the iOS prompt. "Not now" turns the alarm off, and the app never asks again unprompted.
  - The card explains what an alarm can and can't do.
  - One alarm per morning at briefing time, with Stop as its only button. The briefing notification, delivered at the same time, opens the briefing (your decision 2026-12-06 after step 1: "Stop only + notification").
  - It is rescheduled whenever the plan or sleep schedule changes, and removed when it is turned off or in Away mode (P5-F).
  - Denied permission is shown in Settings with a way to fix it.
- [ ] **Settings:**
  - Briefing on or off.
  - The time rule (P5-C).
  - The alarm toggle with its permission state.
  - Away mode keeps the notification and skips the alarm (P5-F); no setting.
- [ ] **Honest copy (PLAN-001 §6).**
  - The UI says the alarm rings even in silent mode, if that holds on your device (S-3).
  - It says the briefing can't include anything the phone doesn't know.
  - It never says "monitoring".
- [ ] **Persistence per P5-E, with tests.** If the schema changes: V4 under ADR-001, with V3 frozen, a V3 fixture, and migration tests from every fixture.
- [ ] **Tests:**
  - Unit tests for the composer, the scheduler entries, the alarm planner (pure: which alarm, when, or none) and settings.
  - UI tests: open the briefing from Today and dismiss it; answer the one-time alarm card with Not now and see the alarm off in Settings (in-memory launch, no real alarm).
- [ ] **Accessibility QA:** AX5, dark mode, VoiceOver labels on the briefing and Settings.
- [ ] Unit tests stay green apart from TD-012.
- [ ] **Device check by you, which is spike S-3:**
  - The alarm under silent mode and Focus.
  - The alarm while the app is closed.
  - The alarm on a locked phone.
  - The notification's timing.

## Current state (evidence, verified 2026-12-06 at `c5fc6f8`)

- **Verified: no briefing exists.** `NotificationKind` covers gym, movement, bedtime, periodicTask, periodicTaskBatch and timeBlock (`Domain/NotificationPlanning.swift`). There is no morning kind and no briefing view.
- **Verified: the inputs all exist locally:**
  - `SleepSchedule`, with wake, bedtime, minimum sleep, wind-down and max late shift.
  - `SleepPlan.night(of:workEndsAt:calendar:)`, which moves wake after late work (`Domain/SleepWindow.swift`).
  - Today's blocks and exceptions through `TodayComposer` and `ScheduleRepository`.
  - `PlanTask.deadline`.
  - Goal sessions and progress through `GoalRepository`.
  - Periodic tasks that are due.
  - Gym split by weekday.
- **Verified: notifications.**
  - One-shot requests over a 7-day horizon (`NotificationPlanner.horizonDays = 7`), capped at 48 pending (`pendingCap`), and reconciled on every refresh (`NotificationScheduler.refresh`).
  - Quiet hours default to 22:00–06:00 (`NotificationPreferences`).
  - Categories and actions are in `NotificationPlanning.swift`.
  - Deep links go through `DeepLinkInbox`.
- **Verified: AlarmKit in the installed SDK (iPhoneSimulator 26.5).**
  - `AlarmManager.shared` provides `requestAuthorization()`, `authorizationState`, `schedule(id:configuration:)`, `cancel(id:)`, `alarms` and `alarmUpdates`.
  - `AlarmConfiguration.alarm(schedule:attributes:stopIntent:secondaryIntent:sound:)`.
  - `Alarm.Schedule` has fixed and relative forms (with recurrence).
  - `AlarmAttributes` is an `ActivityKit.ActivityAttributes`.
  - Buttons run `LiveActivityIntent`s from AppIntents.
  - `AlarmError.maximumLimitReached` exists.
- **Documented** (Apple docs, WWDC25-230, not yet verified here):
  - an `NSAlarmKitUsageDescription` Info.plist string is required;
  - alarms break through silent mode and Focus;
  - a widget extension is needed for countdown and paused Live Activity presentations.
- **Settled in step 1 (simulator, iPhone 17, iOS 26.5):**
  - **Verified:** an alert-only alarm needs no widget extension. It rang about a minute after scheduling, with the app in the background, and Stop dismissed it.
  - **Verified:** the permission prompt shows the usage text; iOS adds that alarms appear even when a Focus is on.
  - **Verified (failure):** an "Open briefing" second button running a `LiveActivityIntent` with `openAppWhenRun` did nothing, and the alarm kept ringing. iOS did call into Anchor, but the App Intents runtime logged "Could not find an intent with identifier OpenBriefingIntent", although the intent was in the bundle's metadata. A build without the debug dylib behaved the same. Whether a device or a widget extension behaves differently is **Unknown**; you chose not to pursue it.
  - **Verified:** two overlapping permission requests are rejected by AlarmKit ("Auth request is already in progress"), so requests are serialized.
- **Unknown, for the device check:** exact behaviour on a locked device (forum reports of late alarms).
- **Verified: the app's Info.plist comes from `project.yml`** (`info.properties`). It has no AlarmKit key today, and there are no entitlements.

## Impact

- **Direct:**
  - New `Domain/MorningBriefing.swift` (composer and value types).
  - New `Domain/BriefingAlarmPlanner.swift` (pure: which alarm, when).
  - New `Services/BriefingAlarmScheduler.swift` (the only AlarmKit caller, behind a small client protocol like `NotificationCenterClient` so tests use a fake).
  - New `Views/Briefing/`.
  - A `NotificationKind.morningBriefing` entry in the planner.
  - Settings rows.
  - `project.yml` (Info.plist usage string).
- **Indirect:**
  - `NotificationScheduler.refresh` builds one more input.
  - `DeepLinkInbox` gets a briefing route.
  - TodayView gets a Morning section.
  - The bridge's action handling gets the new category.
- **Persistence:** depends on P5-E. Option 1 is V4 with defaulted fields on `NotificationPreferences` (lightweight, additive). Option 2 is no schema change. Existing data is never deleted.
- **Dates/time:**
  - The briefing time follows wake, and wake may shift after late work.
  - A pre-scheduled notification and alarm can only reflect the plan as of the last refresh. An overnight change made while the app isn't running can't move them. This is a stated limit.
  - Daylight-saving mornings use wall-clock times, as the sleep window does.
- **Notifications/permissions/privacy:**
  - A **new permission**: AlarmKit. It is asked only when you turn the alarm on.
  - No network, no new background mode, no entitlement, no time-sensitive interruption level (that needs D-03).
  - The notification text contains plan titles on the lock screen, as other reminders already do.
- **Accessibility/UX:**
  - First launch: the briefing is on; the alarm is on but waits for the one-time card (end of setup on a new install, Today after an update).
  - **Onboarding gains one step** (the alarm card), by your decision.
  - States to handle: empty day, Away mode, permission denied, and an alarm that failed to schedule.

## Options considered

### Option A — Notification by default, alarm as an opt-in, briefing computed live (recommended; not chosen)
- **Benefits:**
  - Calm by default.
  - The alarm is available for mornings you want it, with your explicit permission.
  - One source of truth: the screen recomputes from the plan.
- **Costs:** two delivery paths to keep in step (notification and alarm), both behind pure planners with tests.

### Chosen — Notification plus alarm on by default, asked once (your decision 2026-12-06)
- The notification still arrives; the alarm rings once permission is given through the one-time card.
- Costs: a new onboarding step and a Today card; the alarm can replace your normal alarm clock, so Settings says plainly what it does.

### Option B — Alarm only, replacing the notification
- **Benefits:** one path.
- **Costs:**
  - It forces an alarm on everyone, or leaves no briefing for people who don't want one.
  - It replaces your normal alarm clock without being asked.
- **Why not chosen:** too intrusive for a default.

### Option C — In-app briefing only, with no scheduled delivery
- **Benefits:** no new permission or scheduling.
- **Costs:** it doesn't meet "when you wake up". You have to remember to open it.
- **Why not chosen:** misses the goal.

## Decisions required

| Decision | Recommendation | Status |
|---|---|---|
| **P5-A Content and size** (chosen as recommended) | At most 6 items, in this order: (1) the night: "You slept from 23:40; wake moved to 7:30 after late work", shown only when something changed; (2) the first fixed commitment and how long until it starts; (3) deadlines today or tomorrow; (4) goal sessions today with kind and topic; (5) due house tasks as one line ("3 house tasks due"); (6) gym day and split. More than 6 gives "+N more in Today". An empty day says "Nothing fixed today. Your goals: …", or just "A clear day." No streaks, no missed counts. | Chosen by you 2026-12-06 |
| **P5-B Delivery** | **Chosen: "Alarm on by default"**, with permission through **a one-time card in Today** (and at the end of setup for new installs); "Not now" turns it off. The morning notification stays as well. The alarm uses the system's default sound. No "call-like" sound (CallKit misuse; PLAN-001 §3). | Chosen by you 2026-12-06 |
| **P5-C Briefing time** | At your planned wake (`SleepSchedule` wake), moved later after late work exactly as the sleep window moves it, never earlier. You can add an offset (0–60 min after wake). The alternative is a fixed clock time you choose. | Chosen by you 2026-12-06 (recommended) |
| **P5-D Where it shows** | A "Morning" section at the top of Today from wake until 12:00, or until you tap Done, plus a full-screen sheet opened from the notification or alarm. No new tab. | Chosen by you 2026-12-06 (recommended) |
| **P5-E Settings storage** | Schema **V4** adds defaulted fields to `NotificationPreferences`: `briefingEnabled` (true), `briefingOffsetMinutes` (0), `briefingAlarmEnabled` (true, per P5-B), `briefingAlarmCardAnswered` (false; set when you answer the one-time card). This is a lightweight migration under ADR-001, consistent with other reminder settings. The alternative is `@AppStorage`, with no migration but settings split across two stores. Leave TD-013 and TD-016 fields alone, to keep V4 purely additive. | Chosen by you 2026-12-06 (recommended) |
| **P5-F Away mode** | **Chosen: "Briefing yes, alarm no".** In Away mode the morning notification still comes; the alarm doesn't ring. No setting. | Chosen by you 2026-12-06 |
| **AlarmKit usage string** | Add `NSAlarmKitUsageDescription` to `project.yml` ("Anchor can wake you with an alarm for your morning briefing. You choose when; you can turn it off in Settings.") This is a permission prompt, not an entitlement or capability. | Approved by you 2026-12-06 ("Yes, use that text") |

No new ADR is expected:
- V4 follows ADR-001.
- AlarmKit is local and on-device, within the local-only principle.

If step 1 finds that the alarm needs a **widget extension target**, I'll stop and ask before adding a target, because that changes the project's targets.

## Implementation steps

Two milestones. **M1** (steps 1–4) adds no visible UI apart from Settings, and can be checked through tests. **M2** (steps 5–8) adds the screens.

1. **AlarmKit check (simulator).**
   - Add the usage string.
   - A temporary Debug path scheduled an alert-only alarm 1 minute ahead and checked authorization, scheduling, the alert and the second button (removed after the check).
   - Find out whether an extension is needed. If one is, stop and ask.
   - Remove the Debug path or keep it behind `-ui-testing`.
2. **Schema V4 (if P5-E is approved).** Freeze V3. Generate the v3 fixture before any model change. Add the defaulted fields and a lightweight V3→V4 stage. Migration tests from v0, v0-init, v1, v2 and v3.
3. **`MorningBriefing` composer and `BriefingAlarmPlanner`** (pure). Tests with a fixed clock, including scenario 13, a late-work night, an empty day, Away mode, a daylight-saving morning, and an offset that crosses quiet hours.
4. **Delivery:**
   - The morning notification enters `NotificationPlanner` (horizon, cap and reconciliation tests).
   - `BriefingAlarmScheduler` runs behind a client protocol with a fake for tests: schedule, move, cancel, denied, and maximum limit.
   - Quiet hours don't move the briefing notification: it follows the wake you planned, like bedtime, so it arrives with the Stop-only alarm (review finding; this replaces "respects quiet hours" in the acceptance criteria).
   - Settings rows.
5. **Briefing UI and the alarm card:** the one-time alarm card in Today and as the last setup step (onboarding change, by your decision); the Morning section in Today and the full sheet. A deep link from the notification (the alarm has no button into the app).
6. **Copy and states:** permission denied, failed to schedule, empty day, Away mode. Platform limits are stated in Settings.
7. **QA:** UI tests, AX5, dark mode, VoiceOver labels, gallery, reviewer agent.
8. **Docs:**
   - PERSISTENCE (V4), MODULES, DATA_FLOWS (briefing flow), QUALITY and SYSTEM (the permission).
   - ADR-001 amendment line, if V4.
   - Change record, changelog, plans index.
   - A PLAN-001 note that Phase 5 is split.

## Validation

- `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'`, with DerivedData outside the repo. Expected: everything passes apart from the two TD-012 `CaptureInterpreterTests`.
- **New tests:**
  - `MorningBriefingTests`, `BriefingAlarmPlannerTests` and `BriefingAlarmSchedulerTests` (with a fake client);
  - notification planner cases;
  - `SchemaMigrationTests`, if V4;
  - two UI tests.
- **Simulator:** an alarm 1 minute ahead (step 1), the briefing screen, AX5 and dark mode.
- **Cannot be verified here** (your device check, which is spike S-3):
  - the alarm under silent mode, Focus and the lock screen, and while the app is closed;
  - the real wake time after a late-work evening;
  - whether the briefing is useful on a real morning.

## Risks and rollback

- **An alarm that doesn't ring is worse than none.** AlarmKit is new, and there are forum reports of late alarms on locked devices.
  - Until your device check passes, Settings says "Use your usual alarm as well."
  - The notification still arrives either way.
- **Stale times.** The alarm and notification can only move when the app runs (opened, background refresh, or after a status change). A late night logged after the last refresh won't move the alarm. This is stated in Settings. The earlier time rings.
- **Noise.** One notification a day, capped content, and you can turn both off.
- **Schema (if V4).** Additive only, tested from all fixtures. Back up before the first launch. A Phase 4 build has the bridge guard, so after a rollback it shows the error screen rather than losing data. It won't open a V4 store at all (verified at step 2 with a rollback test).
- **New permission.** It is asked only on your tap, and denial leaves everything else working.
- **Rollback:** branch delete before merge. After the first device launch, data rollback needs the backup if V4 was added.

## Progress log

- 2026-12-06, decisions discussed. You chose:
  - P5-A six items in a fixed order;
  - P5-B the alarm on by default, asked through a one-time card in Today (and at the end of setup);
  - P5-C following wake, shifted later after late work;
  - P5-D a Today section plus the full sheet;
  - P5-E schema V4 fields;
  - P5-F in Away mode, the briefing without the alarm;
  - the AlarmKit usage text as proposed.
  The plan still needs your approval before M1 starts.
- 2026-12-06, approved: "Approve, start M1".
- 2026-12-06, step 1 (AlarmKit check). Findings are under Current state. The "Open briefing" button couldn't open the app, so you chose **"Stop only + notification"**: the alarm has only Stop, and the briefing notification at the same time is the way in. No widget extension, no App Intent. The probe code was removed. AlarmKit permission is now granted to Anchor on the development simulator (from the probe).
- 2026-12-06, M1 steps 2–4 implemented:
  - **V4:** V3 frozen (`Models/AnchorSchemaV3.swift`, from `68ca09d`), fixture `AnchorStore-v3.store` generated before any model change, four defaulted `NotificationPreferences` fields, lightweight `v3ToV4`. Migration tests from v0, v0-init, v1, v2 and v3, plus a Phase 4 rollback test (the old build refuses the store, nothing is lost).
  - **Composer and planner:** `Domain/MorningBriefing.swift`, `Domain/BriefingAlarmPlanner.swift`, `Services/BriefingRepository.swift`.
  - **Delivery:** `NotificationKind.morningBriefing` (category `anchor.briefing`, View only), one notification per morning over the 7-day horizon with a one-line summary; `Services/BriefingAlarmScheduler.swift` keeps one alarm per morning in step on every notification refresh and never prompts; unit and UI tests never reach real alarms.
  - **Settings:** a Morning briefing section in Notifications (on/off, arrives at wake or up to 60 min after, Wake alarm with its permission state, and the stated limits).
  - **Reviewer agent:** no high findings. Fixed: the store is now read once per refresh for all mornings, and summaries are skipped when notifications are denied; quiet hours no longer move the briefing, so it arrives with the Stop-only alarm; the Settings text no longer states silent-mode behaviour as fact before S-3; Settings shows the real alarm permission from the start; two stray fixture files are removed; tests added for alarms with notifications denied and for the test-only client.
  - Committed as `fec2454`. Full suite: 357 tests (354 passed, 1 skipped, 2 failed: the known TD-012 `CaptureInterpreterTests`).
- 2026-12-06, your decision on the review's existing-user question: **"Yes, keep them off"**. On the first V4 run, if every other reminder type was off, the briefing and its alarm start off and the alarm card won't ask (`Services/BriefingUpgrade.swift`, once per install, marker in UserDefaults). It also runs at the start of a notification refresh, so a background refresh before the first launch can't schedule a briefing. Full suite: 360 tests (357 passed, 1 skipped, 2 failed: TD-012).
- 2026-12-06, M2 steps 5–8 implemented (lean working mode: targeted tests per step, one full run, one reviewer pass):
  - **Today:** a Morning section from wake until 12:00 (`MorningSectionRule`) with the first three items, "Full briefing · N more" and Done (hidden until tomorrow, `@AppStorage("briefing.doneDay")`). The full briefing opens in a sheet and is recomputed when it opens. Both are in `Views/Briefing/MorningBriefingViews.swift`.
  - **Alarm offer:** the last setup step for a new install (Allow alarm / Not now, with Back), and a one-time card in Today for an existing install while the alarm is on, unanswered and not yet allowed. Both answer through `BriefingAlarmScheduler.answerOffer`; AlarmKit is asked only on Allow.
  - **Notification tap:** the morning notification opens Today and the briefing sheet (`DeepLinkInbox.briefingRequested`).
  - **States:** an empty day shows "A clear day." or your goals; turning the briefing off hides the section; permission denied and failed scheduling were already in Settings (M1). Away mode keeps the briefing without the alarm.
  - **Reviewer agent (sonnet):** no high findings. Fixed: the section follows the new day if Today stays open past midnight; a notification tap waits for setup to finish, read-only sheets give way to the briefing and an open editor isn't interrupted; the alarm step scrolls at large text sizes and has Back; Done has a clear VoiceOver label; the offer's refresh is coalesced; the test-only path still respects the briefing switch; the card reads the alarm permission live. Added `answerOffer` tests.
  - Checked on the simulator (dark mode, `-ui-testing -ui-testing-morning`): the section after setup and the sheet.
  - Full suite after the review fixes: 365 tests (360 passed, 2 skipped: the fixture generator and `testQuickCaptureAddsABlock`, which skips itself late in the evening; 3 failed: the two TD-012 `CaptureInterpreterTests` and `testOpenTheMorningBriefingThenDone`, which looked for Done by its old VoiceOver label). After fixing that test: the two briefing UI tests and `BriefingAlarmTests` + `MorningBriefingTests` (36) pass.

## Outcome

_(Filled at Done.)_
