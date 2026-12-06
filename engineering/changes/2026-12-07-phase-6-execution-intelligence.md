# Change: Phase 6 — Execution intelligence

- **Date:** 2026-12-07
- **Commit / PR:** branch `phase-6-execution-intelligence`: plan `3cc6b09`, M1 `d2989fe`, M2 (this record). No PR, by your choice. Not merged and not pushed.
- **Status:** Implemented. Waiting on your end-of-phase decisions (PLAN-008 progress log) and on real weeks of device data for the thresholds.
- **Related task:** PLAN-008 (PLAN-001 Phase 6)
- **Related ADRs:** ADR-001. V5 follows its rules (amendment line added).

## Why

Anchor already noticed simple routine patterns (morning gym, evening pressure, repeated snoozes). Phase 6 adds patterns about how plans actually go: sessions that keep running over, the part of the day a goal actually gets done, evening workouts lost to late work, and reminders that never lead to anything. Each one is a proposal with its evidence, one at a time. Nothing changes without your OK, and everything stays on the phone.

## What changed

- **Schema V5** (M1): `SuggestionPreferences` gains four defaulted-on switches (`sessionOverrunEnabled`, `timeOfDayFitEnabled`, `workoutAfterLateWorkEnabled`, `ignoredRemindersEnabled`) through one lightweight stage. Migration tests from every older fixture, and a Phase 5a rollback test.
- **Patterns** (M1): `Domain/ExecutionObservations.swift` (pure) reads plain facts that `Services/ExecutionFactsRepository.swift` gathers in one pass. Each pattern has a minimum sample, an evidence line and a confidence; the observation carries its subject (which goal and value, or which reminder type).
- **Accept and Undo** (M1): Accept changes a goal's session length or best time, or turns one reminder type off, and keeps the old value. Undo and reset put it back only while it's still what Accept set, so your own later edit is kept. An Accept that would change nothing is set aside and says so.
- **Today** (M2): the new suggestions use the existing card and detail sheet. For a goal suggestion, Edit adjusts the value in the sheet: a stepper for session length (15-minute steps up to 4 h) or a choice of part of day. What you pick is applied to the same goal, never another. For a reminder suggestion, Edit opens Notifications. A no-op Accept shows a note instead of Undo.
- **Insights** (M2): four more switches under Suggestion types. The reset-all warning says goal times and reminder settings go back too, unless you've changed them since.
- **Accessibility fix** (M2): the suggestion detail's buttons (Try it, Edit, Dismiss) had lost their identifiers to the card's identifier. Found by the new UI test and fixed.

## Validation

- Unit tests: `ExecutionIntelligenceTests` (25, including DST, snooze, late work, undo-keeps-your-edit, no-op accept and edited values), `SchemaMigrationTests` (15, V5). UI test: `testEditAndUndoASuggestionForLongerSessions`, with seeded data (`-ui-testing-overrun`).
- Full suite results are in PLAN-008's progress log.
- Simulator, dark mode: the suggestion, its detail, the session-length editor and the Insights switches.
- **Not verified here:** whether the thresholds suit your real weeks, AX5 on the new editor, and VoiceOver on a device.

## Data and compatibility

- V5 is additive. A Phase 5a build refuses a V5 store and shows the error screen instead of losing data, so back up before the first device launch.
- What an accepted pattern changed goes in the existing `rollbackJSON`; new kinds and keys are stored as strings.

## Risks and follow-ups

- Wrong or nagging suggestions would erode trust. Mitigations: minimum samples, one suggestion at a time, 14-day suppression, a switch per type, and evidence on each.
- The ignored-reminders pattern can only under-count (reminders cleared before the app ran aren't seen).
- Open choices for your review are listed in PLAN-008's progress log.
