# Engineering Change Log

This is a concise human-readable index of meaningful changes. Git commits remain the authoritative detailed history.

Add entries for material changes to architecture, persistence, cross-feature behavior, privacy, or platform integration.

## Entries

| Date | Change | Scope | Record |
|---|---|---|---|
| 2026-12-06 | Engineering baseline initialized. The architecture docs were rewritten from source inspection at `8da4ee3`. Also added: a debt register (TD-001…011), ADR candidates (C-01…09), and the planning workflow (`plans/`, `templates/PLAN-TEMPLATE.md`). No app source, project or data changes. Build and tests were not run. | Docs only | — |
| 2026-12-06 | Phase 0 safety net. Adds the versioned SwiftData schema V1 with a migration plan (ADR-001), migration and rollback tests against fixtures, logged saves, and an error screen instead of a crash. Also: tests for streaks, due dates and seeding, dead code removed, `.derivedData/` untracked. | Persistence, app startup, tests, repo | [record](2026-12-06-phase-0-safety-net.md) |
| 2026-12-06 | Phase 1 reliable notifications. Reminders are one-shot over a rolling 7-day horizon and reconciled on every refresh. Gym follows exercise blocks; timeline blocks get start reminders; movement is suppressed during blocks. Actions now have effects (Start, Skip, Done, +15). Snoozes keep their metadata. Delivery history and authorization status are visible. Adds background app refresh (`UIBackgroundModes: fetch`). No schema change. | Notifications, app lifecycle, Info.plist, tests | [record](2026-12-06-phase-1-notifications.md) |
| 2026-12-06 | Phase 2 UI foundation. Adds an editorial monochrome-and-sage design system with a component kit and a Debug gallery. Navigation becomes Today · Plan · Progress · Settings, and Today is built around Now / Next / Later with glance figures. Every screen is restyled. The deployment target is iOS 26. Adds a UI test target with an in-memory `-ui-testing` launch, and layout fixes at the largest text size. No schema change. | All views, navigation, project (targets, deployment), tests | [record](2026-12-06-phase-2-ui-foundation.md) |
| 2026-12-06 | Phase 3 status and sleep. Schema V2 (`StatusEvent`, `SleepSchedule`, block-reminder toggle) under ADR-001, with a V1 bridge for very old stores. A sleep schedule in Settings protects a sleep window that moves after late work. The planner plans from wake to wind-down, defers to tomorrow after wake, reports what doesn't fit and keeps the day stable. Now gets a status control and Add time / Pause / Done for now, each undoable; offers only act on tap. | Persistence (V2), planner, Today, Settings, notifications (bedtime), tests | [record](2026-12-06-phase-3-status-and-sleep.md) |
