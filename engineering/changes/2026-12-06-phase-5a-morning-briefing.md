# Change: Phase 5a — Morning briefing and wake alarm

- **Date:** 2026-12-06
- **Commit / PR:** branch `phase-5a-briefing`: M1 `fec2454` and `740c261`, M2 `061098c`, then this record of the merge. No PR, by your choice. Merged to local `main` by fast-forward at your request; not pushed.
- **Status:** Implemented. Your device check (spike S-3: the alarm under silent mode, Focus, the lock screen and with the app closed) is pending.
- **Related task:** PLAN-007 (Phase 5a; PLAN-001 Phase 5 is split)
- **Related ADRs:** ADR-001. V4 follows its rules (amendment line added).

## Why

Mornings started with no view of the day until you opened Anchor. Phase 5a gives a short briefing at wake, built on the phone from what Anchor already knows, and an optional real alarm. Nothing leaves the device.

## What changed

- **Schema V4** (M1): `NotificationPreferences` gains `briefingEnabled`, `briefingOffsetMinutes`, `briefingAlarmEnabled` and `briefingAlarmCardAnswered`, all defaulted, through one lightweight stage. Migration tests from every older fixture. If every other reminder type was off before the upgrade, the briefing and its alarm start off (your decision).
- **Briefing** (M1): at most six items in a fixed order: last night if it moved, the first fixed commitment, deadlines today or tomorrow, goal sessions, due house tasks as one line, and the gym day. No streaks and no missed counts. An empty day says "A clear day." or lists your goals.
- **Delivery** (M1): one notification per morning over the 7-day horizon at wake, moved later after late work and never earlier, plus 0–60 minutes. Quiet hours don't move it. An optional Stop-only AlarmKit alarm at the same time, never in Away mode. It never prompts during a refresh. Settings has the switches, the offset, the alarm permission state and the stated limits.
- **Today** (M2): a Morning section from wake until noon, with the first three items, the full briefing in a sheet, and Done until tomorrow. A tap on the morning notification opens it.
- **Alarm offer** (M2): the last setup step for new installs and a one-time Today card for existing ones. AlarmKit is asked only on Allow.

## Validation

- Unit tests: `MorningBriefingTests`, `BriefingAlarmTests` (fake alarm client, offer answers, upgrade rule), notification planner and scheduler cases, `SchemaMigrationTests` for V4. UI tests: `testOpenTheMorningBriefingThenDone`, `testNotNowOnTheAlarmOfferLeavesTheAlarmOff`; every UI test now answers the setup alarm step.
- Full suite results are in PLAN-007's progress log.
- Simulator: the alarm probe (M1 step 1), the Morning section and sheet in dark mode.
- **Not verified here:** the alarm on a real device (S-3), and whether the briefing is useful on a real morning.

## Data and compatibility

- V4 is additive. A Phase 4 build refuses a V4 store and shows the error screen instead of losing data, so back up before the first device launch.
- New local markers: `briefing.upgradeDefaultsApplied` (UserDefaults) and `briefing.doneDay` (AppStorage).

## Risks and follow-ups

- An alarm that doesn't ring is worse than none: until S-3 passes, Settings and the offer say to keep your usual alarm.
- Times only move when the app runs (open, background refresh, status change). A late night logged after the last refresh doesn't move the alarm.
- Phase 5b (Teams, the companion, urgent escalation) waits on S-1, S-2, D-01 and D-03.
