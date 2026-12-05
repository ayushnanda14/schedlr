# Anchor — Claude Code Operating Instructions

## Project identity

Anchor is a personal daily system tracker built as a local-only iOS application using SwiftUI and SwiftData.

**Product principles**
- Local-first: personal data stays on the device. Do not introduce cloud services, remote persistence, analytics, telemetry, or external account dependencies without explicit approval.
- Calm, minimal, reliable UX. Prefer clarity and consistency over novelty.
- Help the user follow through on routines; avoid notification designs that create noise or false confidence.
- Preserve existing product decisions. Ask before changing core interaction patterns or data semantics.

## Read this context first

Before non-trivial work, read:
1. `engineering/README.md`
2. Relevant documents in `engineering/architecture/`
3. Relevant accepted ADRs in `engineering/decisions/`
4. Any approved or in-progress plan in `engineering/plans/` that covers the work
5. Applicable files in `.claude/rules/`

If documentation conflicts with source code, treat source code as evidence of current implementation, but do not silently assume it is the intended design. Report the discrepancy.

## Truth and evidence

Clearly distinguish:
- **Verified**: confirmed by inspecting current source, project configuration, or tests.
- **Documented**: stated in product or engineering documentation but not yet verified in code.
- **Proposed**: a recommendation not yet approved or implemented.
- **Unknown**: insufficient evidence.

Never claim a feature, test, migration, screen, or behavior exists without verifying it. The supplied README is a project brief, not proof that every listed item is implemented.

Do not invent file paths, target names, schemes, deployment settings, data relationships, or product requirements.

## Working agreement

### Small changes
For a localized, low-risk change:
1. Inspect the relevant code and nearby patterns.
2. Make the smallest coherent change.
3. Run appropriate validation.
4. Review the full diff and report what changed.

### Non-trivial changes
For new features, data-model changes, cross-screen changes, refactors, or changes to persistence:
1. Investigate the existing implementation.
2. Map affected views, models, services, utilities, persistence, and tests.
3. Read relevant ADRs and identify constraints.
4. Produce a plan with alternatives, trade-offs, risks, and validation steps, as `engineering/plans/PLAN-NNN-*.md` from `engineering/templates/PLAN-TEMPLATE.md` (lifecycle and skill mapping in `engineering/plans/README.md`). Link any Proposed ADR it depends on.
5. **Stop for human approval before implementation.** Record the approval date and wording in the plan.
6. Implement in small, reviewable increments.
7. Run validation and inspect the complete diff.
8. Update architecture docs, ADRs, and change records where warranted.

Do not treat a plan as approval. Do not make architectural decisions on the user's behalf.

## Architecture principles

- Prefer the simplest design that fits the current requirements.
- Follow established patterns in the repository unless there is a concrete reason to change them.
- Keep SwiftUI views focused on presentation and user interaction.
- Keep domain rules and non-trivial calculations out of view bodies.
- Keep persistence access consistent with the existing SwiftData architecture.
- Avoid unnecessary protocols, generic frameworks, managers, coordinators, and abstraction layers.
- Avoid duplicate sources of truth for state.
- Make state ownership and data flow explicit.
- Keep local-only behavior local. Any network, sync, cloud, analytics, or third-party data transmission requires explicit approval.
- Do not add dependencies or packages without explaining why and obtaining approval.

## SwiftData safety

Before changing a `@Model`, relationship, uniqueness constraint, delete rule, or persisted property:
- Inspect all usages and relationship inverses.
- Determine whether existing on-device stores could be affected.
- Check the project's current schema and migration strategy.
- Explain migration and data-loss risks.
- Propose a safe migration/compatibility approach.
- Obtain approval before implementing a potentially breaking persistence change.

Never casually delete, reset, or overwrite a user's local data store. Never use destructive migration or store-reset steps as a debugging shortcut without explicit approval.

## SwiftUI safety

- Respect the app's existing navigation, state ownership, and composition patterns.
- Avoid putting substantial business logic in `body`.
- Avoid broad view rewrites for narrowly scoped changes.
- Consider loading, empty, error, and first-launch states where relevant.
- Consider Dynamic Type, VoiceOver, safe areas, and light/dark appearance where applicable.
- Do not add notification behavior or background scheduling without checking platform constraints and the existing product intent.

## Validation

First inspect `project.yml`, the `.xcodeproj`, and available schemes before assuming commands or target names.

Use the narrowest useful validation, then broaden it:
- Inspect the diff and changed files.
- Run the relevant build/test command if the Xcode environment is available.
- Prefer simulator builds/tests using the actual discovered scheme and destination.
- If validation cannot run, state exactly why; never report an unrun test as passing.

Do not run destructive commands or modify signing/team settings without approval.

## Documentation and decisions

- Keep `engineering/architecture/` focused on the current, verified system.
- Record meaningful architectural decisions in `engineering/decisions/` using the ADR template.
- Preserve rejected alternatives and superseded decisions.
- Update docs when a change materially alters module boundaries, data flow, persistence, or product behavior.
- Generated maps and indexes must be derived from source and clearly marked with generation time/revision. Never hand-edit generated artifacts.

## Completion report

For non-trivial work, report:
1. Summary of behavior changed.
2. Files and modules affected.
3. Important decisions and rationale.
4. Validation performed and exact results.
5. Data migration / compatibility considerations.
6. Remaining risks, assumptions, and follow-up work.

## Initial repository onboarding

If engineering documentation is incomplete, use `/initialize-project` to inspect the repository and create a verified baseline. Do not fabricate missing details.
