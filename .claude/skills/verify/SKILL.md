---
name: verify
description: Validate a completed Anchor change using the repository's actual Xcode schemes, tests, and project-generation workflow.
---

# Verify change

1. Inspect `git diff --check`, `git status`, and the full diff.
2. Identify actual changed targets and relevant tests.
3. Inspect available schemes and destinations before building.
4. Run targeted tests/builds first.
5. Run broader relevant validation if appropriate.
6. If `project.yml` changed, validate XcodeGen generation according to repository workflow and inspect generated changes.
7. Check for accidental signing, entitlement, bundle ID, capability, or generated-file changes.
8. Report exact commands and outcomes.

Never claim tests passed if they were not run. Never reset simulator/app data or the SwiftData store without explicit approval.
