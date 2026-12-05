---
name: implement
description: Implement an approved Anchor plan with small, reviewable changes and explicit validation.
---

# Implement approved plan

Prerequisites:
- The task and acceptance criteria are clear.
- Impact analysis has been performed for non-trivial work.
- Required architectural/persistence decisions have human approval.

Steps:
1. Re-read the approved plan and relevant ADRs.
2. Make the smallest coherent change.
3. Follow existing Swift, SwiftUI, and SwiftData patterns.
4. Add or update tests for behavior and regressions.
5. Avoid unrelated formatting or refactoring.
6. Validate incrementally.
7. Review the complete diff.
8. Update docs and draft ADR/change record if warranted.

Stop and ask if implementation reveals a material new decision, migration risk, or scope expansion.
