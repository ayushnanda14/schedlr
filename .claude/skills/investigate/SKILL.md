---
name: investigate
description: Investigate a bug or unexpected behavior in Anchor without making speculative edits.
---

# Investigate

1. Reproduce or precisely restate the observed behavior.
2. Trace the user action through view state, services, persistence, and calculations.
3. Inspect date/calendar logic if the behavior is time-dependent.
4. Check seed data, first-launch state, and existing local-store assumptions where relevant.
5. Find related tests and recent Git changes.
6. Identify the most likely causes and evidence for/against each.
7. Propose the smallest diagnostic or corrective next step.

Do not modify source unless separately asked. Do not delete app data or reset stores to reproduce a bug without approval.
