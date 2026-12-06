# PLAN-008: Phase 6 — Execution intelligence

- **Status:** Implemented (M1–M3); merged to local `main` 2026-12-07 by fast-forward, at your request ("Merge to main"). Not pushed. Device checks and real-data tuning pending.
- **Created:** 2026-12-06
- **Approved:** 2026-12-06, by you: "Approve, start M1" (P6-A…P6-F with the recommendations; to revisit before merge). Branch `phase-6-execution-intelligence` from local `main`.
- **Related:**
  - PLAN-001 Phase 6 and decision D-07 (LLM use).
  - Brief: "Execution intelligence" (item 5, the "Execution Intelligence" idea near the end), "Estimated versus actual duration", "learn which reminders lead to successful execution", in `design_conversation.txt`.
  - `docs/smart-scheduling.md`: observation vs preference, evidence and confidence, autonomy ladder levels 1–2.
  - Existing engines: `Domain/ObservationEngine.swift`, `Domain/SuggestionEngine.swift`, `Services/SuggestionCoordinator.swift`, `Views/InsightsView.swift`.
  - ADR-001, only if P6-C chooses schema V5.
- **Why this phase next:** Phase 5b (Teams, the Windows companion, pushes) needs spikes S-1 and S-2 on your work tenant and PC, a paid developer account (D-03) and a network exception to local-only (D-01). Only you can do or decide those. Phase 6 is entirely on the phone.

## Goal

Anchor notices the gap between the day you plan and the day you live, and offers one small, reversible change backed by evidence, instead of another reminder. In the brief's words: "Your evening workouts have been postponed four times this week. Would you prefer scheduling them before work?"

## Acceptance criteria

- [ ] Four new observations, all deterministic and computed on the phone from data Anchor already stores (P6-A):
  1. **Sessions run longer than planned:** for one goal, sessions repeatedly need Add time or finish well after their planned end.
  2. **Better at one time of day:** for one goal, sessions planned in the morning get done much more often than those planned in the evening, or the other way round.
  3. **Workouts slip after late work:** exercise blocks in the evening go undone on days when a Working or Running late status ran past their start.
  4. **Reminders that never lead to action:** one reminder type is delivered often but almost never followed by Start, Done or the activity within an hour.
- [ ] Each comes with its evidence ("4 of the last 5 study sessions ran over, by about 25 min") and a confidence band, and stays quiet below its minimum sample. No streaks, no missed counts, no guilt wording.
- [ ] Each maps to one reversible change you confirm (P6-E):
  - 1: the goal's session length (for example 60 → 90 min);
  - 2: the goal's best time (Morning / Afternoon / Evening);
  - 3: the Fitness goal's best time, earlier in the day;
  - 4: turning that reminder type off, or just leaving it, in Notifications.
- [ ] One suggestion at a time, through the existing Today suggestion slot and Insights (P6-B). Accept is undoable; Not now suppresses that observation for 14 days, as today.
- [ ] Insights shows the new observations' current evidence and has an on/off for each type.
- [ ] Nothing changes the schedule, a goal or a setting without your tap. No LLM, nothing leaves the phone (P6-D).

## Current state (evidence, verified 2026-12-06 at `8d45100`)

- **V:** `ObservationEngine` computes three observations from `ObservationFacts` (gym completion times, evening pressure days, snoozes and low-priority completions) over a 14-day lookback with a 7-day freshness rule (`SuggestionPolicy`). `SuggestionEngine` picks one by confidence and maps it to a `RoutineSuggestion` with an edit target.
- **V:** suggestions persist as `RoutineSuggestionRecord` (`observationKindRaw`, `preferenceKeyRaw`), responses as `SuggestionResponseEvent`, accepted changes as `LearnedPreference` with a rollback payload (`PreferenceRollback`). Unknown raw values fall back to `.morningGymConsistency` / `.preferMorningGym`.
- **V:** per-type on/off lives in `SuggestionPreferences` as one Bool per kind (`morningGymEnabled`, `eveningPressureEnabled`, `repeatedSnoozeEnabled`). New kinds have nowhere to store their switch without a schema change (P6-C).
- **V, the data the new observations need already exists:**
  - planned blocks: `TimeBlock` (start, end, `goalID`, kind);
  - completions: `ActivityCompletionEvent` (`timeBlockID`, `occurredAt`, kind);
  - Add time and Done for now: `ScheduleChangeEvent` (before/after start and end, reason) from `NowActions`;
  - statuses: `StatusEvent` (kind `working`/`runningLate`, `startedAt`, `endedAt`);
  - reminders: `NotificationEvent` (kind, `plannedFireAt`, outcome) and `ActionEvent` (outcome, `occurredAt`);
  - goals: `Goal.sessionMinutes`, `Goal.preferredTime`.
- **U:** how often your real data meets the thresholds. The simulator store can't open (see PLAN-007), so tuning is from tests with representative data only.

## Impact

- **Direct:** `Domain/SuggestionDomain.swift` (kinds, keys, edit targets, policy, facts), `Domain/ObservationEngine.swift`, `Domain/SuggestionEngine.swift`, `Services/SuggestionCoordinator.swift` (facts and accept/undo for goal changes), `Views/InsightsView.swift`, the Today suggestion row and its detail sheet, `SuggestionPreferences` (if V5).
- **Indirect:** `GoalPlanner` and the Today goal offer read `sessionMinutes` and `preferredTime`, so an accepted change affects future planning only; blocks already placed don't move. Notification settings for suggestion 4.
- **Persistence:** P6-C. Option A adds four defaulted Bools to `SuggestionPreferences` through a lightweight V4→V5 stage. New raw values in `RoutineSuggestionRecord` and `LearnedPreference` are strings, so no stage is needed for them; but an older build would misread them as the gym kind. The V5 bump keeps older builds from opening the store (they show the error screen, nothing is lost), the same protection as V3 and V4.
- **Dates/time:** "morning / evening" by the block's local start hour; day grouping with the store's calendar; DST mornings in tests.
- **Notifications/privacy:** no new permission, no network. Suggestion 4 only changes your own reminder settings, with Undo.
- **UX states:** nothing shows until there's enough evidence (most new installs see nothing for 1–2 weeks); Away mode skips planning-related suggestions as today; Dynamic Type and VoiceOver for the evidence text.

## Options considered

### Option A — Extend the existing observation → suggestion pipeline (recommended)
- Reuses the evidence model, confidence bands, one-at-a-time rule, suppression, undo and Insights that Phase 0–4 already test.
- Cost: the per-type switches need V5 (or another home, P6-C).

### Option B — A separate "Patterns" screen with its own engine
- More room to show trends, but a second source of truth for suggestions, and more UI to build and test. Not chosen.

### Option C — Learn silently and adjust plans automatically (autonomy level 3)
- Contradicts the product contract that changes need your confirmation (D-04 kept level 2). Not chosen.

## Decisions required

You asked to settle these at the end; the plan proceeds with the recommendation for each, and any can change before merge.

| # | Decision | Recommendation | Status |
|---|---|---|---|
| P6-A | Which patterns first | The four above. Later: "postponed right after meetings" and "sleep after late work" (need more history to be fair). | Proceeding with recommendation |
| P6-B | Where they appear | Existing Today suggestion slot (one at a time, after replan and goal offers) and Insights | Proceeding with recommendation |
| P6-C | Where the new on/off switches live | Schema V5: four defaulted Bools on `SuggestionPreferences`, lightweight stage under ADR-001. Alternative: `@AppStorage` (no schema change, but splits one setting across two stores). | Proceeding with recommendation |
| P6-D | LLM (D-07) | None in this phase. Revisit only behind an interface, off by default, on-device first. | Proceeding with recommendation |
| P6-E | What Accept changes | The goal's session length or best time, or one reminder type; future planning only, undoable | Proceeding with recommendation |
| P6-F | Thresholds | 14-day lookback (28 for time of day), fresh within 7 days; at least 4 goal sessions, 3 per part of day, 3 late-work evenings, 6 reminders; see `SuggestionPolicy` | Proceeding with recommendation |

## Implementation steps

Two milestones, as in PLAN-007. Lean working mode: targeted tests per step, one full run and one reviewer pass per milestone.

**M1 — engine and persistence (no new UI apart from Insights switches)**
1. **Schema V5 (if P6-C stays A).** Freeze V4, generate the v4 fixture before any model change, add the four defaulted fields and a lightweight `v4ToV5` stage. Migration tests from every fixture.
2. **Facts and observations** (pure, fixed clock): extend `ObservationFacts` with per-goal session outcomes (planned start/end, completed at, extensions), evening exercise blocks with overlapping late statuses, and per-kind reminder deliveries with follow-up actions. Four observation functions with thresholds, evidence and confidence; tests for each threshold edge, an empty history, Away days, undone completions and a DST day.
3. **Suggestions and accept/undo:** new kinds, preference keys and edit targets; `SuggestionCoordinator.accept` applies the goal or reminder change with a rollback payload; undo restores it. Tests.

**M2 — screens**
4. **Today and the detail sheet:** the new suggestion copy with its evidence, Accept / Not now / Edit (Edit opens the goal editor or Notifications).
5. **Insights:** current evidence for the new kinds and the four switches.
6. **QA:** UI test for accepting and undoing a goal suggestion; AX5, dark mode, VoiceOver labels; reviewer pass.
7. **Docs:** PERSISTENCE (V5), MODULES, DATA_FLOWS (flow 8), QUALITY; ADR-001 amendment line; change record, changelog, plans index; PLAN-001 Phase 6 note.

**M3 — your end-of-phase review (approved 2026-12-07: "Approve, start M3")**

Your answers to the review items, and how each would be built. No schema change: everything new is stored in existing string fields.

8. **One per pattern and target** (item 1, you: "One per pattern and target"). An accepted change silences only its own target: the same goal (by ID) or the same reminder type. Another goal or type can still get its own suggestion, still one at a time on Today. The target is already in `rollbackJSON`; pending records get it there too. Insights lists each accepted change separately, and reset works per change. *My default, say if not:* Not now also applies per target, so dismissing "longer Study sessions" doesn't hide one for another goal.
9. **Briefing can be offered off; bedtime stays protected** (item 2, you: "Briefing only"). The briefing counts as answered if you tap its notification or open the Morning sheet that day. Opening the sheet records an opened outcome for that morning's briefing.
10. **Best time of day looks back 21 days** (item 3, you: "21 days"). `timeOfDayLookbackDays` 28 → 21; the other thresholds are unchanged.
11. **Deliveries inferred from the schedule** (item 4, you: "Infer from the schedule"). When a refresh schedules a reminder, record it as scheduled; when a refresh removes one before its time, record it as withdrawn. A reminder whose time passed while still scheduled counts as delivered, if notifications were allowed then. The new outcome values are stored as strings. *Corrected during M3:* an unknown outcome string reads as `.delivered`, not "unknown"; this is safe only because no older build opens a V5 store. Deliveries the app did see still de-duplicate against these.
12. **Re-check before applying** (item 7, you: "Re-check before applying"). Today refreshes the suggestion after a goal edit. Accept checks the goal still has the value the suggestion showed; if not, nothing changes and it says "Your goal changed. Check the new suggestion."
13. **Sheet title** (item 6, you: rename): "Suggestion" and "Edit suggestion" for every kind.
14. **Kept as is** (you): Edit adjusts the value in the sheet (item 5); the remaining under-count after item 11 (notifications off) is stated in the evidence only if it applies.

Validation for M3: unit tests for each item (per-target silencing and reset, briefing answered by the sheet, the 21-day edge, inferred deliveries with withdrawn, de-duplicated and permission-off cases, the stale-goal accept), the existing UI test, one full run and one reviewer pass.

## Validation

- `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'` with DerivedData outside the repo. Expected: all pass apart from the two TD-012 `CaptureInterpreterTests`.
- New tests: `ExecutionObservationTests` (each pattern, thresholds, DST), suggestion mapping and accept/undo, `SchemaMigrationTests` for V5, one UI test.
- Simulator: the suggestion in Today and Insights with representative UI-test data, dark mode and AX5.
- **Cannot be verified here:** whether the thresholds are right for your real weeks. That needs your device data over a couple of weeks.

## Risks and rollback

- **Wrong or nagging suggestions erode trust.** Minimum samples, freshness, one at a time, 14-day suppression, a switch per type, and evidence shown with each.
- **Changing a goal changes future plans.** Only future planning reads it; Undo restores the old value; blocks already placed don't move.
- **Schema (V5).** Additive, tested from all fixtures; back up before the first device launch. An older build refuses a V5 store and shows the error screen instead of losing data.
- **Rollback:** delete the branch before merge. After a device launch with V5, data rollback needs the backup.

## Progress log

- 2026-12-06, drafted after Phase 5a merged. You said: "lets proceed with it. we can figure out the decisions and on device checks at the end". 
- 2026-12-06, approved: "Approve, start M1".
- 2026-12-06, M1 steps 1–3 implemented (lean mode):
  - **V5:** V4 frozen (`Models/AnchorSchemaV4.swift`, copies from `8d45100`), fixture `AnchorStore-v4.store` generated before any model change (with a non-default briefing offset), four defaulted `SuggestionPreferences` Bools, lightweight `v4ToV5`. Migration tests from every fixture, plus a Phase 5a rollback test (the old build refuses the store; nothing is lost).
  - **Patterns:** `Domain/ExecutionObservations.swift` (pure) and `Services/ExecutionFactsRepository.swift` (one pass over the store per evaluation, date-limited fetches). The observation carries its subject (goal and value, or reminder type); `SuggestionEngine` builds the copy; `SuggestionCoordinator.accept` applies it and keeps the old value in `rollbackJSON`.
  - **Reviewer agent (sonnet):** no data-loss findings. Fixed: Undo and reset only restore while the value is still what accept set, so your own later edit is kept, and a reminder undo touches only its own type; an accept that would change nothing (goal gone or already set) is set aside like Not now and says "Already set that way. Nothing changed."; the Fitness goal's time is left to the workout patterns, so two patterns never propose opposite times; a snoozed reminder's second delivery is not counted again; workouts count for "after late work" from 17:00, and a status you never ended runs to the end of its day; the store reads are limited to the window and indexed once. Tests added for each.
  - **For your review at the end** (implementation choices within the approved decisions):
    1. One accepted change per pattern: after you accept, say, "turn off movement reminders", the same pattern doesn't suggest another reminder type (or another goal) until you reset it in Insights. Calm, but it may hide a second real pattern. Alternative: key by pattern and target.
    2. Bedtime reminders and the morning briefing are never offered off by the ignored-reminders pattern (sleep protection).
    3. Best time of day looks back 28 days (the others 14), because it needs sessions in two parts of the day.
    4. Only deliveries the app saw are recorded, so reminders cleared before the app ran are missing: the ignored-reminders pattern can only under-count.
  - Targeted tests: `ExecutionIntelligenceTests` (24), `ObservationEngineTests`, `SuggestionCoordinatorTests`, `SchemaMigrationTests` (15) pass. Full suite after the fixes: 391 tests (387 passed, 2 skipped: the fixture generator and `testQuickCaptureAddsABlock`, which skips itself late in the evening; 2 failed: the known TD-012 `CaptureInterpreterTests`).
  - M1 adds no screens beyond what existed: the new suggestions use today's suggestion card and sheet, which shows the proposed change as is. M2 brings Edit into the goal or Notifications and the four switches in Insights.
- 2026-12-07, M2 steps 4–7 implemented (you said: "Start M2"):
  - **Today:** for a goal suggestion, Edit adjusts the value in the sheet (session length: stepper in 15-minute steps up to 4 h; best time: part of day). `SuggestionCoordinator.accept(_:editedSubject:)` applies it only to the same goal or reminder type, and logs the response as Edited. For a reminder suggestion, Edit opens Notifications. A no-op Accept shows "Already set that way. Nothing changed." instead of Undo.
  - **Insights:** four switches (Sessions running over, Best time of day, Workouts after late work, Ignored reminders); the reset-all warning now says goal times and reminder settings go back too, unless you've changed them since.
  - **UI test** `testEditAndUndoASuggestionForLongerSessions` with seeded data (`-ui-testing-overrun`: a 60-min Study goal whose last 5 sessions each got 30 min more). It edits 90 → 75 min, checks the goal's line changed, then Undo restores it. It found that the detail sheet's Try it / Edit / Dismiss buttons had lost their identifiers to the card's own: fixed (the card identifier was unused). Early in the day a goal offer outranks the suggestion (existing order), so the test answers Not now to it first.
  - **Reviewer agent (sonnet):** no high or medium findings. Fixed: the length stepper could start outside its range when a goal's length wasn't a quarter hour, or go past 4 h; it now runs from the proposal (or current + 15) to 4 h.
  - Simulator, dark mode: suggestion, detail, length editor and the Insights switches look right. AX5 and VoiceOver not checked (left for the device pass).
  - Full suite: 393 tests (390 passed, 1 skipped: the fixture generator; 2 failed: the known TD-012 `CaptureInterpreterTests`). After the stepper fix, `ExecutionIntelligenceTests` (25) and the UI test pass again.
  - **Also for your review at the end:**
    5. Edit adjusts the value in the sheet rather than opening the goal editor (the plan said "opens the goal editor"): one place, and Undo stays exact. Reminder suggestions do open Notifications.
    6. The suggestion sheet is titled "Experiment" / "Edit experiment" for every kind, including these patterns (existing copy since PLAN-004). A neutral "Suggestion" may read better.
    7. If you change a goal's length yourself while a suggestion is showing, its "Now X min" line is stale until Today refreshes; Accept still sets the proposed value.
- 2026-12-07, end-of-phase review with you ("Yes, review now"): item 1 → one per pattern and target; item 2 → briefing only (bedtime stays protected); item 3 → 21 days; item 4 → infer from the schedule; item 5 → keep in-sheet Edit; item 6 → rename to "Suggestion"; item 7 → re-check before applying. Written up as M3 above; waiting for your OK to start.
- 2026-12-07, M3 approved: "Approve, start M3".
- 2026-12-07, M3 implemented (steps 8–13):
  - **Per target:** observations carry a target key (pattern plus goal or reminder type), kept in the record's existing `rollbackJSON`. The patterns return every candidate, best first. Accept, Not now, Undo and reset act on that target only; Insights resets each accepted change on its own. A record or preference saved before M3 has no key and still silences its whole pattern.
  - **Briefing:** offered off by the ignored-reminders pattern **only while its wake alarm is off**, because the alarm rings only with the briefing on (found while building; turning the briefing off would silently stop your alarm). Opening the Morning sheet records an in-app opened event once a day, which answers that day's briefing, including when you open it before the notification. Bedtime stays protected.
  - **21-day window** for best time of day.
  - **Ledger** (`Services/NotificationLedger.swift`): each refresh records what is scheduled (once per reminder and time) and what it took back before its time, or everything pending while notifications are off. A scheduled reminder whose time passed counts as delivered unless it was replaced or taken back first. Deduplicated against deliveries the app saw. Remaining limit: if you revoke permission in iOS Settings and no refresh runs before a reminder's time, it still counts.
  - **Re-check:** Accept applies nothing when the goal no longer has the value shown (or the proposed one); Today says "Your goal changed. Check the new suggestion." and refreshes.
  - **Titles:** "Suggestion" and "Edit suggestion".
  - **Reviewer agent (sonnet):** no high or medium findings. Fixed: a stale suggestion could store another goal's evidence counts; Insights reset buttons had duplicate identifiers. Not changed: the ledger is never pruned (TD-020; pruning deletes stored rows, so it needs your OK).
  - Tests: per-target accept, Not now, reset and undo; a pre-M3 preference; briefing with and without the alarm; opening the sheet; bedtime; the 21-day edge; the stale-goal accept; ledger recording, a cleared delivery, a withdrawn one, permission off, moved and returning reminders; ledger plus seen delivery counted once. Full suite: 409 tests (406 passed, 1 skipped: the fixture generator; 2 failed: the known TD-012 `CaptureInterpreterTests`). After the review fixes, the suggestion suites (54) and the UI test pass.

## Outcome

_(Filled at Done.)_
