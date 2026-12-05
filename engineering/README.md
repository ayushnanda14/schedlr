# Anchor Engineering Knowledge Base

**Baseline verified:** 2026-12-06 at commit `8da4ee3`. Start with `architecture/SYSTEM.md`.

This directory contains the durable engineering context Claude Code should consult and maintain.

## Sources of truth

| Information | Preferred source |
|---|---|
| Current behavior | Application source code and tests |
| Product intent | Product requirements and explicitly approved decisions |
| Architecture | `architecture/` (must be checked against source) |
| Historical rationale | `decisions/` ADRs |
| Current task state | Approved plans in `plans/`, plus the active conversation |
| Change history | Git history and `changes/` summaries |
| Generated structure | `generated/` (never manually edit) |

## Evidence labels

Use **Verified**, **Documented**, **Proposed**, or **Unknown** when describing important system facts.

## Directory guide

- `architecture/`: current system map, module boundaries, data flow, persistence, and platform integrations.
- `decisions/`: Architecture Decision Records. Accepted decisions are durable constraints until superseded. Includes the ADR candidates list.
- `plans/`: Approval-gated plans for non-trivial work (Draft → Approved → In progress → Done). See `plans/README.md` for the workflow and the skill that covers each step.
- `changes/`: concise records of meaningful engineering changes; Git remains the authoritative code history.
- `technical-debt/`: observed issues with evidence, impact, and suggested remediation.
- `templates/`: reusable ADR, plan, and change-record templates.
- `generated/`: machine-generated indexes and graphs, if/when tooling is added.

## Maintenance rules

1. Do not document an assumption as an implementation fact.
2. Cite source paths and symbols when describing code structure.
3. Prefer updating an existing document over creating duplicates.
4. Update architecture docs only when the architecture materially changes.
5. Every ADR must have a status and date.
6. Mark replaced ADRs as `Superseded`; link to the replacement.
7. Keep task-specific scratch notes out of permanent architecture docs.
