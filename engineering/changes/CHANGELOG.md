# Engineering Change Log

This is a concise human-readable index of meaningful changes. Git commits remain the authoritative detailed history.

Add entries for material changes to architecture, persistence, cross-feature behavior, privacy, or platform integration.

## Entries

| Date | Change | Scope | Record |
|---|---|---|---|
| 2026-12-06 | Engineering baseline initialized. The architecture docs were rewritten from source inspection at `8da4ee3`. Also added: a debt register (TD-001…011), ADR candidates (C-01…09), and the planning workflow (`plans/`, `templates/PLAN-TEMPLATE.md`). No app source, project or data changes. Build and tests were not run. | Docs only | — |
| 2026-12-06 | Phase 0 safety net. Adds the versioned SwiftData schema V1 with a migration plan (ADR-001), migration and rollback tests against fixtures, logged saves, and an error screen instead of a crash. Also: tests for streaks, due dates and seeding, dead code removed, `.derivedData/` untracked. | Persistence, app startup, tests, repo | [record](2026-12-06-phase-0-safety-net.md) |
