---
description: Build, test, and XcodeGen validation
---

# Build and test rules

- Inspect `project.yml`, Xcode project settings, schemes, targets, and available destinations before choosing commands.
- If `project.yml` is changed, determine whether `xcodegen generate` is required and inspect generated diffs.
- Do not edit generated project files as a substitute for editing the source specification unless the repository's workflow explicitly requires it.
- Run targeted tests first, then broader validation for non-trivial changes.
- Do not claim a build or test passed unless the command actually ran successfully.
- If Xcode or a simulator is unavailable, state the limitation and provide the exact unrun validation.
- Do not change signing teams, bundle identifiers, entitlements, or capabilities without approval.
