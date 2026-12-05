---
description: SwiftData models, persistence, and migration safety
---

# SwiftData rules

- Inspect the complete model graph and ModelContainer setup before persistence changes.
- Trace all reads/writes and relationship inverses.
- Evaluate optionality, defaults, uniqueness, delete rules, and existing local-store compatibility.
- Explain migration risks and data-loss scenarios before implementation.
- Require human approval for potentially breaking schema or migration changes.
- Never delete or reset user data as a debugging shortcut without explicit approval.
- Keep persistence operations consistent with existing repository patterns.
- Test date-sensitive and relationship behavior with representative data.
