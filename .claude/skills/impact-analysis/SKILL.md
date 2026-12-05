---
name: impact-analysis
description: Trace the likely impact of a proposed change across Anchor's SwiftUI views, SwiftData models, services, date logic, and tests before implementation.
---

# Impact analysis

Before changing code:

1. Restate the requested behavior and acceptance criteria.
2. Locate relevant source symbols and tests.
3. Trace direct references, call sites, state ownership, and data flow.
4. For persisted data, inspect model relationships, container configuration, schema, and migration path.
5. Check date/time-zone and day-boundary behavior for routines, streaks, late-night mode, and recurrence.
6. Check navigation, accessibility, first-launch, empty, and error states.
7. Identify local-only/privacy implications and platform permissions.
8. Identify likely co-change files from Git history if available; treat co-change as a risk signal, not proof of dependency.
9. List validation tests.

Return:
- Change summary.
- Affected files/types grouped as direct, indirect, and possible.
- Data and persistence impact.
- Risks ranked by severity.
- Unknowns.
- Proposed implementation sequence.
- Tests/build validation.

Do not implement. For non-trivial changes, request human approval of the plan.
