# PLAN-010: Log "Going to bed" in the app

- **Status:** Done (committed on local `main`)
- **Created:** 2026-12-07
- **Approved:** 2026-12-07. You chose the design proposed in chat: "yes build it, ask before counting it if before wind-down".
- **Related:** PLAN-005 (statuses, sleep window), TD-018 (forgotten status ends at wind-down), PLAN-003 (reminders).

## Goal

You can say "Going to bed" in the app, for example when you missed the bedtime notification. Anchor records the time, ends whatever status was open, and stops tonight's bedtime cue. History shows the bedtime you planned next to the one you actually went to bed at.

## Design

- **Stored as a status.** It's a new `StatusKind.asleep`, shown as "In bed", kept in the existing `StatusEvent` with `kindRaw` "asleep". There's no schema change. An older build reads the unknown kind as `.custom`, and older builds can't open a V5 store anyway.
- **Not busy time.** `occupiesTime` is false for it, so it never moves bedtime and the TD-018 rule ignores it.
- **Not in the status picker.** It doesn't appear in the status sheet, which uses its own explicit list.
- **Starting it.** It starts like any status: it ends the open one, and Undo restores that.
- **Ending it.** It ends by itself at the usual wake time of its night. A time before this morning's usual wake belongs to the night before.
- **Where you can tap it:**
  - Today's Wind-down row gets a "Going to bed" button.
  - From wind-down until your usual wake, a "Tonight" row stays up with the same button. Once you've tapped it, the row shows "In bed since 22:40".
  - Tapping it before tonight's wind-down asks "Going to bed now?" first.
  - The bedtime notification's "Wind down" action logs it too, but only from half an hour before the usual wind-down to the usual wake. A reminder tapped the next morning from Notification Center only acknowledges it.
- **Reminders.** Once you're in bed, that night's bedtime cue is skipped, and a pending "+15" bedtime snooze is withdrawn.
- **History.** A "Went to bed" entry shows the time against your usual bedtime.

## Validation

- Unit tests:
  - the store, including the night a time belongs to, ending at wake, and Undo;
  - the planner skipping the cue and the snooze;
  - the notification action;
  - the History entry.
- UI check in the simulator.
- One full run and one reviewer pass.

## Risks

- Tapping it by mistake is undoable through the usual Undo notice.
- If you're in bed but awake on your phone, Today still says "In bed". That's harmless.

## Progress log

- 2026-12-07: approved and started.
- 2026-12-07: implemented.
  - Simulator check at 02:08, dark mode:
    - After midnight the "Tonight" row shows last night's Wind-down with the button, and the row for the coming evening has no button.
    - Tapping it shows "In bed at 2:08 AM" with Undo, and the status line reads "In bed · Since 2:08 AM".
  - Not verified: the dialog that asks before wind-down. The check is in the view, with no unit test, and the simulator's time was 02:00, so it couldn't be tried there. Check it on the phone before 21:45.
- 2026-12-07: full suite, 434 passed, 0 failed, 1 skipped (the fixture generator). One reviewer pass (sonnet) found no high-severity issues. Changes made after it:
  - A "Wind down" tap outside bedtime only acknowledges the reminder.
  - The Tonight row has its own accessibility identifier.
  - Added tests: still in bed before wake, and a stale tap that only acknowledges.
  - After the changes: status, router and planner tests (62) and all UI tests (13) pass.

## Outcome

Done as approved. Things left as they are:
- After midnight the row uses the usual night, so a late-finish shift isn't shown there.
- Confirming "Going to bed" during the day is allowed. It asks first, as you chose.
- The "In bed" status ends at the next refresh or when the app opens after your usual wake.
