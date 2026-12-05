---
description: SwiftUI view composition, state, and accessibility
---

# SwiftUI rules

- Inspect neighboring views and established patterns before adding a new screen or component.
- Make state ownership explicit; avoid duplicated sources of truth.
- Keep view bodies declarative and move non-trivial domain logic into suitable testable code.
- Use the narrowest appropriate state and observation mechanism supported by the project's deployment target.
- Avoid broad view rewrites for localized requirements.
- Consider loading, empty, error, and first-launch states.
- Preserve navigation and interaction patterns unless a change is approved.
- Consider Dynamic Type, VoiceOver, contrast, safe areas, and touch target size.
- Do not assume a view's appearance proves its persistence behavior; trace the data flow.
