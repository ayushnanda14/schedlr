# PLAN-012: Sleep and wake follow-ups

- **Status:** Implemented; merged into local `main` 2026-12-11 (user: "Merge into main"), not pushed; device check pending (user)
- **Created:** 2026-12-11
- **Approved:** 2026-12-11, by you: "Approve as recommended". P12-A to P12-E as recommended.
- **Related:** [Roadmap 2](ROADMAP-2-assistant-and-mom.md) phase A; PLAN-007 (briefing, AlarmKit wake alarm); PLAN-010 ("Going to bed"); PLAN-003 (reminder actions, ledger); ADR-001 (schema V6); D-03 and PLAN-011 (time-sensitive delivery, still open).

## Goal

Anchor follows up like someone who is in the room:
- **After the wake alarm it asks "Are you up?"** If you don't answer, a second alarm rings.
- **If last night's bedtime wasn't logged, it asks when you got to sleep**, and you answer from the notification.
- **A reminder you ignored comes back once**, then stops.

## Acceptance criteria

- [x] **Wake check.** N minutes after each morning's wake alarm (setting, 5–30, default 10), a notification asks "Are you up?" with *I'm up* and *10 more minutes*.
- [x] **Backup alarm.** A second AlarmKit alarm is scheduled N+5 minutes after the first. *I'm up* cancels it with the app closed. *10 more minutes* moves the check and the backup by 10, at most twice.
- [x] **Sleep question.** For a morning whose night has no bedtime logged, a notification asks "When did you get to sleep?" with *On time*, *About an hour late* and *Enter time* (typed, e.g. "1:30"). The answer is stored exactly as "Going to bed" stores it, at that time. Logging bedtime any other way removes the question.
- [x] **Same question in the app.** Today's Morning section shows it with a time picker until answered or midday, so a missed notification isn't a dead end.
- [x] **One follow-up.** Gym and block-start reminders that get no action are re-posted once after 20 minutes, marked "Still on?", with the same buttons. Never more than once.
- [x] **Settings** in Sleep settings: wake check on/off and delay; sleep question on/off. Follow-up on/off in Notification settings.
- [x] **Away mode:** no wake check and no backup alarm, as for the main alarm (P5-F).
- [x] **Schema V6** under ADR-001: V5 frozen first, a V5 fixture, migration tests from every fixture. Existing data opens unchanged.
- [x] Tests for every rule below pass with a fixed clock and the fakes; the full suite stays green (474 unit tests with 1 skipped, 15 UI tests, `** TEST SUCCEEDED **`, at `2e40388`).
- [ ] **Device check by you:** typed answer from the lock screen; backup alarm rings with the app closed; *I'm up* stops it.

## Current state (evidence)

All Verified on `main` at `c4bc069` unless marked.
- The wake alarm is one AlarmKit alarm per briefing time. `BriefingAlarmPlanner.alarmTimes` returns the times, and `reconcile` matches alarms by minute, so extra times need no new mechanism (`Domain/BriefingAlarmPlanner.swift`).
- `BriefingAlarmScheduler.sync` runs inside every `NotificationScheduler.refresh`, including the one after a notification action (`Services/NotificationScheduler.swift:152`, `NotificationCenterBridge.handle`). So an action can cancel an alarm without opening the app.
- The alarm has only a Stop button; a second button's intent never ran (`Services/AlarmClient.swift` comment, PLAN-007 step 1). The follow-up therefore has to be a notification.
- Bedtime is a `StatusEvent` of kind `asleep`, started by `goToBed()` at the current time only. `bedLoggedNights(since:)` and `usualNight(containing:)` exist (`Services/StatusRepository.swift:196-246`). There is no way to log a past bedtime.
- Nights already answered are fed to the planner (`bedtimeAnsweredDays`), which is the pattern to copy for "woke up" and "sleep logged".
- `NotificationCenterBridge.handle` receives only the action identifier; typed text from `UNTextInputNotificationResponse` isn't read.
- `CaptureInterpreter.extractClock` parses times like "1:30" and "11pm" but is private.
- The ledger records `scheduled` and acted outcomes per request (`Services/NotificationLedger.swift`), enough to tell "fired and not answered".
- Schema is V5 with V1–V4 frozen and fixtures v0…v4 (`Models/AnchorSchema.swift`, `AnchorTests/Fixtures`).
- The pending cap is 48 of iOS's 64 (`NotificationPlanner.pendingCap`).
- **Unknown:** how many alarms AlarmKit allows one app. `maximumLimitReached` exists and is handled, but the limit isn't documented.

## Impact

- **Direct:**
  - `Domain/NotificationPlanning.swift`: kinds `wakeCheck`, `sleepCheck`; actions *I'm up*, *10 more minutes*, *On time*, *About an hour late*, *Enter time*; two categories.
  - `Domain/NotificationPlanner.swift`, `Domain/BriefingAlarmPlanner.swift`: plan the new notifications, backup alarm times and follow-ups.
  - `Services/NotificationActionRouter.swift`, `NotificationCenterBridge.swift`, `NotificationScheduler.swift`: new actions, typed text, new planner inputs.
  - `Services/StatusRepository.swift`: `logBedtime(at:)` for a past time.
  - `Models/NotificationPreferences.swift`, `Models/AnchorSchema.swift`, new `AnchorSchemaV5.swift` (frozen copy).
  - `Views/SleepSettingsView.swift`, `NotificationSettingsView.swift`, `Views/Briefing/MorningBriefingViews.swift`.
- **Indirect:** History's "Went to bed" entry now also shows answered nights. Execution-intelligence patterns that read bedtimes get more data. `FakeNotificationCenter` and the alarm fake gain nothing new.
- **Persistence:** four new fields on `NotificationPreferences` with defaults (lightweight). No data is rewritten. Rolling back to a V5 build would not open a V6 store, as with every earlier version.
- **Dates/time:** a bedtime answered in the morning belongs to the night before; `usualNightDay` already decides this. Typed times before noon mean after midnight; from noon on, the evening before.
- **Notifications/permissions/privacy:** no new permission; AlarmKit and notifications are already granted. Nothing leaves the device. Up to three more notifications on a morning and one more per ignored gym or block reminder.
- **Accessibility/UX states:** the Morning question at the largest text size, dark mode, VoiceOver; alarms denied (wake check still comes, no backup); notifications off (in-app question only).

## Options considered

### Wake follow-up
- **A. Notification plus a pre-scheduled backup alarm (recommended).** The backup exists from the start and is cancelled by your answer, so it rings even if the app never runs again.
- **B. Schedule the backup only when the check goes unanswered.** Rejected: nothing runs at that moment unless iOS wakes the app.

### Where the settings live
- **A. Schema V6, fields on `NotificationPreferences` (recommended).** Same place as the briefing settings.
- **B. UserDefaults.** Rejected: a second home for settings, and they'd be outside the store's tests.

### Follow-ups
- **A. One follow-up for gym and block starts only (recommended).** Tasks, movement and the briefing stay single.
- **B. Follow up everything, or repeat until answered.** Rejected: it would hit the 48 cap and teach you to ignore Anchor.

## Decisions required

| ID | Decision | Recommendation |
|---|---|---|
| P12-A | Schema V6 for the four settings | Yes, under ADR-001 |
| P12-B | How persistent the wake-up is | One check, one backup alarm, *10 more minutes* at most twice, then the backup rings regardless |
| P12-C | Backup alarms for how many mornings ahead | Next 2 mornings only, until the AlarmKit limit is known; the main alarm keeps its 7 |
| P12-D | Which reminders get the one follow-up, and the gap | Gym and block starts; 20 minutes |
| P12-E | Wake check and sleep question on by default | On for installs with the alarm on; off otherwise |

## Implementation steps

**M1: wake check and sleep question**
1. **Schema V6.** Freeze V5 into `AnchorSchemaV5.swift`, add the fields, generate the V5 fixture, extend the migration tests.
2. **Past bedtime.** `logBedtime(at:)` in `StatusRepository`; make the clock parser reusable; tests for the night a time belongs to.
3. **Planner.** `wakeCheck` at alarm + N and `sleepCheck` at alarm + N + 10 for unlogged nights; backup alarm times for the next 2 mornings; inputs "up answered" and "bed logged" days from the ledger and statuses.
4. **Actions.** Categories with a text-input action; the bridge passes typed text; router effects: *I'm up* (records it, the next sync cancels the backup, brings the sleep question forward), *10 more minutes* (cap 2), the three sleep answers. An unreadable typed time re-asks once.
5. **UI.** Settings rows and the Morning-section question, shown as a gallery for your OK before building.
6. Targeted tests, one full suite, one reviewer pass, commit.

**M2: one follow-up**
7. Planner emits "Still on?" for gym and block reminders that fired within the gap with no action in the ledger; an action or a completed block removes it. Setting, tests, full suite, reviewer pass, commit.
8. Close: update `DATA_FLOWS.md`, `PERSISTENCE.md`, the debt register, a change record, and this plan's outcome.

## Validation

- Planner tests: check and backup times, Away mode, alarm off or denied, a logged night removes the question, the 2-morning limit, follow-up fires once and never after an action.
- Router and bridge tests with `FakeNotificationCenter` and the alarm fake: *I'm up* cancels the backup; *10 more minutes* stops at two; each sleep answer writes the right time on the right night; typed "1:30", "11pm" and nonsense.
- Migration tests from v0, v0-init and v1…v5.
- UI tests for the Morning question and the settings rows.
- Command: `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'`. Baseline to confirm before step 1 (last recorded: 434 passed, 1 skipped).
- **Can't be verified in a simulator:** real alarm ringing and cancelling with the app closed, typed replies on the lock screen, delivery under Focus.

## Risks and rollback

| Risk | Mitigation |
|---|---|
| AlarmKit refuses the extra alarms | Backups limited to 2 mornings; main alarms are scheduled first; the failure already shows in Settings |
| iOS doesn't run the action handler quickly and the backup rings after *I'm up* | Device check; if it happens, the check moves earlier relative to the backup |
| Too many morning notifications | The sleep question only comes for unlogged nights; each part has its own switch |
| Follow-ups push the pending set over 48 | Not mitigated as first planned. Follow-ups are pre-scheduled for every gym and block reminder in the next 24 hours and removed when you respond, so those reminders roughly double their pending requests (TD-021). Movement is still dropped first at the cap |
| A wrong bedtime answer | It's a normal status entry: Undo right away, editable in History as today |
| Banners still disappear | iOS setting: Settings → Notifications → Anchor → Banner Style → Persistent. Time-sensitive delivery waits on D-03 |

Rollback: each milestone is its own commit; reverting M2 leaves M1 intact. A V6 store can't be opened by a V5 build.

## Progress log

Branch `plan-012-follow-ups`, from `main` at `a40c058`.

| Step | Commit | Note |
|---|---|---|
| Fixture | `48175e8` | V5 migration fixture, generated before the schema bump |
| 1 Schema V6 | `de31fc8` | Four settings fields, V5 frozen, migration tests |
| 2 Past bedtime | `8bf0744`, `23c29ab` | `logBedtime(at:)`, clock parser, bedtime date helper; fix: a logged bedtime is always ended |
| 3 Planner | `f5d465d` | Wake check, sleep question and backup alarm planned |
| 4 Actions | `d64e7f5`, `3253f0d` | Effects of the five new actions; fix: tests kept the model container alive |
| 5 UI | `cb5a7c8`, `49dc707` | Settings rows and the in-app sleep question; fix: footnote, night-key tests, light screenshots |
| 7 Follow-up | `4f594dd` | One "Still on?" for ignored gym and block reminders |
| Final review fixes | `8ddfe3b`, `2e40388` | See below |
| 8 Docs | this commit | Docs, change record, close |

Step 6 (targeted tests, one full suite, review) was done per milestone as work went on, not as a commit. A whole-branch review covered both milestones instead of one per milestone.

**Review findings fixed** (whole-branch review: no Critical, 5 Important, small items; a scoped re-review confirmed all addressed):
- Typed 12-hour bedtimes ("10:30" typed at 11:00, "1", "11") are read as the evening before; an unmarked 12:xx is read as just after midnight; a time outside the night asks again once. The sheet stays open and says so.
- The backup alarm is scheduled only while notifications are allowed.
- Opening the wake check counts as answering it.
- `.again` follow-ups are not counted as reminders in the execution facts, and their responses count for the original.
- A wake check answered after midnight still belongs to its morning (the day comes from the identifier).
- The wake-check text doesn't promise a backup alarm that failed to schedule.
- Six tests kept only a context and not its container; a bridge-level typed-answer test was added; doc comments and the sleep-question toggle (disabled without the briefing) were tidied.

**Test results:**
- Full suite at `4f594dd` (before the review fixes): 465 unit tests (1 skipped) and 15 UI tests, `** TEST SUCCEEDED **`.
- Full suite at `2e40388` (final code): 474 unit tests (1 skipped, 0 failures) and 15 UI tests (0 failures), `** TEST SUCCEEDED **`.
- Targeted runs after the fix commits: `** TEST SUCCEEDED **` (235 unit and 2 UI tests after `8ddfe3b`; then the router, capture and status tests after `2e40388`).

## Outcome

**Shipped (merged into local `main` 2026-12-11):** schema V6 with four settings; the wake check ("Are you up?" with *I'm up* and *10 more minutes*, at most twice); a backup AlarmKit alarm 5 minutes after it for the first 2 mornings; the sleep question from the notification (*On time*, *About an hour late*, typed time) and in Today, stored as a normal bedtime; one "Still on?" follow-up for ignored gym and block reminders; settings for each. Away mode gets no wake check or backup alarm. Typed bedtimes follow the rule recorded in `DATA_FLOWS.md` flow 15.

**Left:**
- **Device check by you** (not verified by anyone): a typed answer from the lock screen; the backup alarm ringing with the app closed; *I'm up* stopping it; behavior under Focus. Also the AlarmKit per-app alarm limit (TD-022).
- Debt: TD-021 (follow-ups pre-scheduled, doubling pending requests), TD-022, TD-023 (quiet hours), TD-024 (simulator), TD-025 (UI test), TD-026 (small gaps).
- Persistent banners are an iOS setting (Settings, Notifications, Anchor, Banner Style, Persistent). Time-sensitive delivery waits on D-03.
- Merge to `main` is your call. A V6 store can't be opened by an older build; back up first.

Change record: [2026-12-11-sleep-and-wake-follow-ups](../changes/2026-12-11-sleep-and-wake-follow-ups.md).
