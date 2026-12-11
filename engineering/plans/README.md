# Plans

Plans are the approval gate for non-trivial work: new features, data-model changes, changes that span screens, refactors, and persistence changes (see `CLAUDE.md` → "Non-trivial changes"). A plan records what will change, why, how it is validated, and who approved it. That way, approval is explicit and nobody has to reconstruct it from the conversation later.

Small, localized changes don't need a plan file.

## Lifecycle

`Draft → Approved → In progress → Done`. A plan can also be `Abandoned` or `Superseded`.

| Status | Meaning | Who moves it |
|---|---|---|
| Draft | Investigation and impact analysis are done, and the plan is waiting for review. | Claude |
| Approved | The user explicitly approved it in chat, with the date and their words recorded. | User only |
| In progress | Implementation has started, following the plan. | Claude |
| Done | Implemented and validated, with a change record linked. | Claude, after validation |
| Abandoned / Superseded | Not pursued, or replaced by `PLAN-NNN`. The file is kept. | Claude or the user |

A plan is not approval. "Approved" requires an explicit yes from the user. Approval to implement one plan does not carry over to another plan or to added scope.

## Workflow and the skills that support it

1. **Investigate:** the `investigate` skill or the `investigator` agent, for behavior and bugs.
2. **Impact analysis:** the `impact-analysis` skill. Its output fills the plan's "Impact" section.
3. **Design choices:** the `architecture-review` skill or the `architect` agent, when there are material alternatives.
4. **Decisions:** if a material decision is needed, draft a Proposed ADR (the `document-decision` skill) and link it. Implementation waits until that ADR is Accepted.
5. **Approval:** the user approves the plan. Record the date and their words in the plan.
6. **Implement:** the `implement` skill. Stop and update the plan if new scope, a migration risk, or a new decision appears.
7. **Verify:** the `verify` skill, plus the `reviewer` agent for an independent look at the diff.
8. **Close:** write a change record in `engineering/changes/` (when warranted), set the plan to Done, and update the architecture docs if boundaries, data flow, or persistence changed.

## Naming

- Files are named `PLAN-NNN-short-title.md` and numbered in sequence. Start from `engineering/templates/PLAN-TEMPLATE.md`.
- Keep scratch notes and tool transcripts out of plan files. Record conclusions and evidence only.

## Index

| Plan | Title | Status | ADRs | Change record |
|---|---|---|---|---|
| [PLAN-001](PLAN-001-adaptive-execution-roadmap.md) | Adaptive execution roadmap (phases 0–6, spikes S-1…S-3, decisions D-01…D-07) | Approved (direction); amended 2026-12-06 (UI foundation moved to Phase 2) | to be drafted per decision | — |
| [PLAN-002](PLAN-002-phase-0-safety-net.md) | Phase 0: safety net (versioned schema, failure visibility, tests, repo hygiene) | Done (device check pending) | ADR-001 (Accepted) | [2026-12-06](../changes/2026-12-06-phase-0-safety-net.md) |
| [PLAN-003](PLAN-003-phase-1-reliable-notifications.md) | Phase 1: reliable, plan-driven notifications | Done (device check pending: user) | — (P1-A/B decisions in plan) | — |
| [PLAN-004](PLAN-004-phase-2-ui-foundation.md) | Phase 2: UI foundation (light-green design system, Today·Plan·Progress·Settings, Today Now/Next/Later, iOS 26) | Implemented; merged to local `main` (device check pending: user) | — (P2-A…P2-D in plan) | [2026-12-06](../changes/2026-12-06-phase-2-ui-foundation.md) |
| [PLAN-005](PLAN-005-phase-3-status-and-sleep.md) | Phase 3: status, interruptions and sleep-protected replanning (schema V2) | Done; merged to local `main` (device check pending: user) | ADR-001 (V2 under its rules; amended) | [2026-12-06](../changes/2026-12-06-phase-3-status-and-sleep.md) |
| [PLAN-006](PLAN-006-phase-4-goals.md) | Phase 4: goals and interview preparation (schema V3, Goals tab, workout as a fitness goal) | Implemented; merged to local `main` (device check pending: user) | ADR-001 (V3 under its rules; amended) | [2026-12-06](../changes/2026-12-06-phase-4-goals.md) |
| [PLAN-007](PLAN-007-phase-5a-morning-briefing.md) | Phase 5a: local morning briefing and optional AlarmKit wake alarm (Teams and the companion wait for spikes S-1/S-2 and D-01/D-03) | Implemented; merged to local `main` (device check S-3 pending: user) | ADR-001 (V4 under its rules) | [record](../changes/2026-12-06-phase-5a-morning-briefing.md) |
| [PLAN-008](PLAN-008-phase-6-execution-intelligence.md) | Phase 6: execution intelligence (four local patterns, one reversible suggestion at a time; schema V5 for the switches) | Implemented (M1–M3); merged to local `main` (device checks pending) | ADR-001 (V5) | — |
| [PLAN-009](PLAN-009-hardening.md) | Hardening: date-proof tests, AX5 text, README, one-time backfill, injectable dates, soft-delete reads | Done; committed on local `main` | — | — |
| [PLAN-010](PLAN-010-going-to-bed.md) | "Going to bed" in the app: logs bedtime, skips that night's cue, History vs usual | Done; committed on local `main` | — | — |
| [PLAN-011](PLAN-011-measure-before-paying.md) | Measure before paying: Teams-notification spike on the work PC decides whether Phase 5b needs the paid Apple account | Approved; spike running on your PC | — | — |
| [ROADMAP-2](ROADMAP-2-assistant-and-mom.md) | Roadmap 2: assistant-and-mom (phases A–G: follow-ups, location, late nights, quizzes, home training, progress, experience pass) | Approved (direction) 2026-12-11; each phase needs its own plan and approval | per phase | — |
| [PLAN-012](PLAN-012-sleep-and-wake-follow-ups.md) | Sleep and wake follow-ups: wake check with backup alarm, sleep question, one follow-up (schema V6) | Implemented; merged into local `main` 2026-12-11, not pushed; device check pending (you) | ADR-001 (V6) | [record](../changes/2026-12-11-sleep-and-wake-follow-ups.md) |
| [PLAN-016](PLAN-016-home-training-and-walks.md) | Home training and daily walks (Roadmap 2 phase E + walks): "Where I train" switch, no-equipment program, walk nudges with optional step count (schema V7) | Implemented on branch, not merged; device check pending (you) | ADR-001 (V7) | [record](../changes/2026-12-11-home-training-and-walks.md) |
| [PLAN-018](PLAN-018-experience-pass.md) | Experience pass (Roadmap 2 phase G): one-tap Today, motion and haptics, one voice, shortcuts, then widgets and a Live Activity (no schema change) | Done 2026-12-12; Live Activity device check open (you) | ADR-002 | [record](../changes/2026-12-12-experience-pass.md) |
| [PLAN-019](PLAN-019-daily-plan-and-lighter-tracking.md) | A proposed day from your usual week, checklist you control, free-text home workout log, late bedtimes, large Now widget (schema V8) | Implemented on branch, not merged; device check pending (you) | ADR-001 (V8) | [record](../changes/2026-12-12-daily-plan-and-lighter-tracking.md) |
