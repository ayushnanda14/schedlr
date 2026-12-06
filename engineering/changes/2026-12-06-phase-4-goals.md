# Change: Phase 4 — Goals and interview preparation

- **Date:** 2026-12-06
- **Commit / PR:** branch `phase-4-goals`: M1 `ef4354b`, M2 the commit after it (see `git log main..phase-4-goals`). No PR, by your choice. Merged to local `main` by fast-forward (`78b131a`); not pushed.
- **Status:** Implemented. The M2 review questions are decided; your device check is pending.
- **Related task:** PLAN-006 (Phase 4 of PLAN-001, amendment 1)
- **Related ADRs:** ADR-001. V3 follows its rules; the amendment records the V1-bridge guard.

## Why

Long-term goals such as interview preparation lived outside the day. Workout had a schedule; nothing else did. Phase 4 gives a goal a weekly target and lets Anchor suggest where its sessions fit, without adding anything you didn't accept and without counting what you missed.

## What changed

- **Schema V3** (ADR-001, M1):
  - V2 is frozen as nested copies.
  - V3 adds `Goal`, `GoalTopic` and `GoalMilestone`, optional goal fields on `TimeBlock`, and an optional note on `ActivityCompletionEvent`, through one lightweight stage.
  - The opener only uses the V1 bridge for stores made entirely of V1 entities.
- **Goal planning** (M1):
  - `GoalPlanner` places a goal's sessions across the week's remaining days, around sleep, commitments, blocks and statuses.
  - It uses the preferred time first, then any time, and reports what doesn't fit.
  - Missed sessions leave no backlog.
- **Goals tab** (M2), between Plan and Progress:
  - An empty state, the Interview preparation preset (seven editable topics) and blank goals.
  - The editor covers the weekly target, best time, an optional start time, days, target date and topics.
  - The goal screen shows this week's progress, "Plan this week" (preview, then Add, with Undo), what's coming up, topics with revision state, milestones, notes after mock interviews, Today suggestions on/off, Pause and Delete.
  - The Fitness goal links to Workout.
- **Today** (M2):
  - **Goal-session subtitles:** a goal session shows its kind and topic in its row and in Now, for example "Study · Arrays and strings".
  - **One suggestion:** when a goal is behind for the week and has nothing today, Today suggests one session that fits today. Add is undoable. Not now hides it until tomorrow. The suggestion is planned again when you tap Add, so a stale one adds nothing.
  - **Mock-interview note:** after Done on a mock interview, an optional note sheet appears.
  - **Session titles:** editing a goal session no longer renames the goal's activity. The title shows read-only in the editor.
  - **No suggestion on an overloaded day:** while today has schedule pressure, the pressure notice shows instead (your decision).
  - **A suggestion stays until you answer it** with Add or Not now (your decision on P4-D).
- **Progress** (M2): a Goals section above History, showing each goal's week, time and topics covered. There are no missed counts.
- **Fitness goal:**
  - It is created once from your gym weekdays and gym hour.
  - Changing the gym split in Settings keeps it in step.
  - Its sessions are exercise blocks, so the gym reminder follows them.
  - It pauses itself while every gym day is Rest and comes back with a gym day (your decision; derived, nothing stored).
  - A workout logged in the Workout screen counts.
- **Kit:**
  - `AnchorNotice` gets an optional second, quieter action. At accessibility sizes, when it has two actions, they move to their own row.
  - `AnchorButtonStyle` gets a `tint`.
- **Tests:** unit tests went from 249 to 313 and UI tests from 7 to 10. A Debug-only `-ui-testing-goal-session <study|mockInterview>` launch adds a goal session in progress.

## Data, privacy and platform

- **Persistence:** three new models and optional fields, all lightweight. Existing data opens unchanged (fixture tests from v0, init, V1 and V2).
  - Rolling back to a Phase 3 build loses statuses, the sleep schedule and goals.
  - **Back up the device before the first launch of this build.**
- **UserDefaults:** `goalOffer.dismissed` holds today's dismissed goal IDs. It stays on the device and clears itself the next day.
- **Privacy:** goals, topics and notes are local personal data. There is no network, no new permission and no new background mode.
- **Development simulator:** its store was opened during M1 by an uncommitted draft of V3, so the committed build can't open it. You see the error screen, and the store is untouched. Devices are not affected. See PLAN-006 progress log.

## Validation

- `xcodebuild test`, scheme `Anchor`, iPhone 17 / iOS 26.5, after your decisions: 323 tests (313 unit, 10 UI). 320 passed, 1 skipped (fixture generator), 2 failed (the known TD-012 `CaptureInterpreterTests`). In an earlier full run `testSwitchingTabs` timed out opening Plan and passed twice alone (known flake).
- **Reviewer agent on the M2 diff:** no high findings.
  - Fixed: a stale Today suggestion, goal-session title edits renaming the goal's activity (M1 L1), a possible crash removing a topic, the notice at AX5, button colours, the plan button after the target date, and the UI-test race.
  - **Also fixed:** all notice actions disappeared. `AnchorNotice`'s new closure property captured trailing closures, so no notice action was showing, Undo included. Found by the existing UI tests.
- **Simulator, in-memory launch:** Today with a goal session, the Goals list and the goal screen in dark mode, and the goal screen in light mode at AX5 (`engineering/plans/PLAN-006-gallery/`).
- **Not verified:**
  - The Today suggestion notice on screen at AX5.
  - VoiceOver end to end.
  - A real store opening V3 on your device.
  - A real week of use.

## Follow-ups

- **Device check** (PLAN-006 Validation).
- **Repair or reset of the development simulator's store**, only with your OK.
