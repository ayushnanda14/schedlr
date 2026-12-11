# Change: Experience pass: Today, motion, one voice, Shortcuts, widgets, Live Activity (PLAN-018)

- **Date:** 2026-12-12 (built 2026-12-11)
- **Commit / PR:** branch `plan-018-experience-pass`, merged into `main` at `52a0b8c` and pushed with `9f26afa`. Close-out on branch `plan-018-close` (`45b23ac`). No PR, by your choice.
- **Status:** Done. Your phone check of the Live Activity is still open.
- **Related task:** PLAN-018 (Roadmap 2, phase G)
- **Related ADRs:** ADR-002 (extensions never open the store; widgets read only a snapshot file). No schema change.

## Why

You wanted Anchor to feel always around. That means something on the lock screen and home screen, quicker taps in Today, and one consistent voice.

## What changed

- **Today:** `TodayView` is split into section files. The Now card has one main button, with *Add 15 min* and *Pause* shown as buttons. Checklist, periodic and timeline rows complete with one tap or swipe.
- **Motion and voice:** completing something plays a short animation and a haptic, and numbers animate when they change. With Reduce Motion on, things cross-fade instead of moving. `engineering/COPY.md` sets one voice, used for every notification and for Today.
- **Shortcuts:** *Going to bed*, *I'm up*, *Start workout* and *Log status* run the same store functions as the in-app buttons. They have guards instead of an undo.
- **Outside the app:**
  - **Widgets:** a widget extension with an app group. Now/Next and goal widgets read a snapshot JSON the app writes (ADR-002).
  - **Live Activity:** shows the current block or status, with a countdown, Done and +15.

## Impact

- **New target:** `AnchorWidgets`. **New capabilities:** an app group and Live Activities. Approved in P18-A. The signing team was unchanged.
- **Data:** the store did not move. No extension opens it.

## Decisions

- **Approved 2026-12-11:** "Approve as recommended" (P18-A to P18-F). Widget gallery: "Yes, wire them in".
- **2026-12-12:** before the app's first open, the widget text stays "Nothing planned right now" ("Keep it as is").

## Validation

- **Full suite on `main` at `e8014dd`** (iPhone 17, iOS 26.5): 642 unit tests (1 skipped) and 29 UI tests, 0 failures.
- **Accessibility audit:** the close-out added `testTodayPassesTheAccessibilityAuditAtLargestTextInBothAppearances`. It passes in light and dark at the largest accessibility text size.
  - It skips elements partly off screen or under the tab bar. For those, iOS's audit samples the tab bar's pixels, and that gave a false contrast failure on the reminders-off banner.
- **On your phone:** the widgets were added and "look good" (2026-12-11), and your data stayed in place.

## Still open

- Your phone check of the Live Activity: Dynamic Island, countdown, Done and +15, and ending.
- VoiceOver walked through on a device; the Action button on a device.
- The audit covers Today only. Other screens aren't audited yet.
