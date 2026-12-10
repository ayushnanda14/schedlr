# Change: Sleep and wake follow-ups (PLAN-012)

- **Date:** 2026-12-11
- **Commit / PR:** commits `48175e8` to `2e40388` and this one, on branch `plan-012-follow-ups` (from `main` at `a40c058`). Not merged. There is no PR, by your choice.
- **Status:** Implemented; device check pending (you)
- **Related task:** PLAN-012 (Roadmap 2, phase A)
- **Related ADRs:** ADR-001 (schema V6 amendment). No new ADR.

## Why

Anchor should follow up like someone in the room: ask "Are you up?" after the wake alarm and ring a backup if you don't answer, ask when you got to sleep if last night wasn't logged, and ask once more about a gym or block reminder you ignored.

## What changed

- **Schema V6.** Four defaulted fields on `NotificationPreferences`: `wakeCheckEnabled`, `wakeCheckDelayMinutes` (5 to 30, default 10), `sleepQuestionEnabled`, `followUpEnabled`. V5 is frozen, with a V5 fixture generated before the change. `WakeCheckUpgrade` sets the wake check and sleep question from the alarm setting once per install.
- **Wake check.** "Are you up?" at alarm + N minutes, with *I'm up* and *10 more minutes* (at most twice, 10 minutes each). Needs the briefing and wake alarm on; none in Away mode.
- **Backup alarm.** A second AlarmKit alarm 5 minutes after the wake check, for the first 2 mornings, scheduled only while notifications are allowed. *I'm up* (or opening the wake check) removes it on the refresh that follows the action.
- **Sleep question.** For a morning whose night has no bedtime: "When did you get to sleep?" with *On time*, *About an hour late* and *Enter time* (typed). Answers are stored as an `asleep` `StatusEvent` through the new `logBedtime(at:)`. A typed time with no am/pm after the usual wake or after now means the evening before; an unmarked 12:xx means just after midnight; accepted from 6 hours before the usual bedtime until the usual wake; otherwise asked once more, then dropped.
- **In the app.** The same question in Today's Morning section, with a time picker and Undo.
- **One follow-up.** Gym and block reminders with no response come back once, 20 minutes later, titled "Still on?", pre-scheduled for the next 24 hours and removed when you respond.
- **Settings.** Sleep settings: wake check and delay, sleep question. Notification settings: "Remind me once more".
- **Bridge and router.** The bridge passes typed text from the notification; the router handles the five new actions.
- **Execution facts.** `.again` deliveries are not counted as reminders, and their responses count for the original.
- **Docs.** `DATA_FLOWS.md` (flows 9, 15), `MODULES.md`, `PERSISTENCE.md`, `QUALITY.md`, ADR-001 amendment, debt TD-021 to TD-026.

## Impact

- Views: `SleepSettingsView`, `NotificationSettingsView`, Today's Morning section (`SleepQuestionSheet`).
- Models / persistence: schema V6, four fields. No data rewritten. Bedtime answers are ordinary status entries (Undo, editable in History).
- Services / calculations: `NotificationPlanner`, `BriefingSettings`, `BriefingAlarmPlanner`, `NotificationScheduler`, `NotificationActionRouter`, `NotificationCenterBridge`, `StatusRepository`, `ExecutionFactsRepository`, `CaptureInterpreter.clockTime`.
- Navigation / app lifecycle: none.
- Platform permissions / background behavior: no new permission. Up to three more notifications on a morning and one more per ignored gym or block reminder. The backup alarm uses AlarmKit, which is already granted. Nothing leaves the device.

## Decisions

Approved 2026-12-11 as recommended: P12-A to P12-E (see the plan). Rulings made during the work, all in the plan's progress log: work on a branch; one whole-branch review for both milestones; an unmarked typed 12:xx means just after midnight (a noon answer needs "pm").

## Validation

- **Full suite at `2e40388`** (`xcodebuild test`, scheme `Anchor`, iPhone 17 simulator, iOS 26.5): 474 unit tests (1 skipped, the fixture generator; 0 failures) and 15 UI tests (0 failures), `** TEST SUCCEEDED **`. At `4f594dd` it was 465 unit (1 skipped) and 15 UI, also green. The simulator log shows "unknown model version" noise from the app host's own store (TD-024); it fails nothing.
- **Review:** whole-branch review (most capable model): no Critical, 5 Important and small items, all fixed in `8ddfe3b` and `2e40388`; a scoped re-review confirmed them. Earlier tasks had a review each.
- **Not run:** anything on a real device. The simulator can't show a lock-screen typed answer, a backup alarm ringing with the app closed, *I'm up* stopping it, or behavior under Focus.

## Risks and follow-up

- **Device check (you):** typed answer from the lock screen; backup alarm with the app closed; *I'm up* stops it; behavior under Focus. Unknown until then: whether iOS runs the action handler quickly enough that the backup doesn't ring after *I'm up*.
- AlarmKit's per-app alarm limit is unknown (TD-022).
- Follow-ups roughly double the pending requests of gym and block reminders (TD-021) and ignore quiet hours (TD-023).
- Small gaps in the sleep question (TD-026), simulator problems (TD-024), a brittle UI test (TD-025).
- Persistent banners are an iOS setting (Settings, Notifications, Anchor, Banner Style, Persistent). Time-sensitive delivery waits on D-03.
- A V5 or earlier build can't open a V6 store. Expected to show the error screen with nothing lost (not tested). Back up before the first V6 launch.
