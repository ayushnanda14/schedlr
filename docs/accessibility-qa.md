# Accessibility and visual QA — Phase 2 (PLAN-004)

Last run: 2026-12-06, branch `phase-2-ui-foundation`, iPhone 17 simulator (iOS 26.5).
Screenshots: `engineering/plans/PLAN-004-gallery/` (light/dark Today) and `engineering/plans/PLAN-004-gallery/qa/` (largest text size, dark).

Labels: **Verified** = checked in this run (simulator screenshot, XCUITest, or source). **Device** = still needs a person on an iPhone; the simulator can't show it.

## Result of the 2026-12-06 pass

Setup: dark appearance, text size `accessibility-extra-extra-extra-large` (AX5), real simulator data, every tab plus Workout, Nutrition and Skincare. Today was also checked again at the standard size, in light mode, after the fixes.

| # | Screen | Finding at AX5 | Fix | Status |
|---|---|---|---|---|
| 1 | Today: Next / Later rows | The time stayed in a side column, so titles wrapped one word per line | `AnchorTimeBlockRow` puts the time above the title at accessibility sizes | Verified fixed |
| 2 | Progress: range picker | Segments cut off ("4 w…", "12…") | New `anchorSegmentedPicker()`: segmented normally, a menu at accessibility sizes. Used in Progress, Settings (Mode), Capture details (Type) and Onboarding (Sex) | Verified fixed (Progress, Settings) |
| 3 | Settings: Weight / Height steppers | The trailing value pushed the label until words broke mid-word ("Weig/ht") | At accessibility sizes the title and value share one wrapping line, like the Age row | Verified fixed |
| 4 | Skincare: Active row | The label and menu split words ("Suggeste/d", "Azela/ic a…") | The menu goes under the label at accessibility sizes | Verified fixed |

Checked with no problem found: Plan, Nutrition (figures stack; weigh-in field and Save stay usable), Workout rest day, and Today's glance and notice.

Seen, but left as is:
- At AX5 the tracked section labels ("ALSO TODAY · DAY") are large and wrap. They are still readable, so they are not capped.
- Settings, Notifications and Insights rows use the system font inside `Form`, while custom screens use Lato. The rows stay legible; aligning them is optional polish.

## Checklist for future passes

### Dynamic Type
1. Set text size to AX5 (`xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`, then relaunch the app).
2. No word breaks mid-word, and nothing is cut off with "…" except the title of a long user-entered item.
3. Rows that put a label beside a value or control must change layout at `dynamicTypeSize.isAccessibilitySize`, not only shrink. Use `AnchorTimeBlockRow`, `anchorSegmentedPicker()` or the Skincare `AnyLayout` pattern.
4. Controls keep a hit area of at least 44 pt (`AnchorCompactActionButton`, filter chips, check rows). Verified in source.

### VoiceOver
Verified in source and through XCUITest queries:
- `AnchorTimeBlockRow` reads as one element with the value Earlier, Now or Later.
- `AnchorCheckRow` reads as a button with the value Done or Not done.
- `AnchorNotice` with an action keeps its button reachable (`.contain`). The UI test `testCompleteAndUndoChecklistItem` uses this.
- The menu pickers keep their label: "History range", "Active", "Mode".

**Device:** the order VoiceOver reads Today in (date, mode, glance, Now, Next, checklist), and that hints read naturally.

### Reduced motion
Verified in source: `AnchorMotion.fade` and `AnchorMotion.snappy` return no animation when Reduce Motion is on. Check rows and the capture sheet use them.
**Device:** turn on Reduce Motion, complete a checklist item and open capture details. Nothing should bounce or scroll-animate.

### Dark mode
Verified: every main screen was captured in dark mode at AX5, and Today in light and dark at the standard size. Text stays readable on the warm black background, the sage accent stays distinct, and attention states use the amber colour together with an icon or text, never colour alone.

### Empty and error states
Verified in source:
- Workout rest day shows "No lifts today" (seen in this pass).
- Progress weight with no weigh-ins says "Log a weigh-in in Nutrition" (seen in this pass).
- `AnchorEmptyState` is used for House tasks when Away or empty, and for History with no events.
- If the store can't open, `StoreUnavailableView` shows an error code and deletes nothing (ADR-001).

Not seen in this pass: the weight chart with two or more weigh-ins, and House task rows (they need Living Alone mode with tasks due).

## Identifiers for UI tests

- In `AnchorAID`:
  - `today.add`, `tab.today`, `tab.plan`, `tab.progress`, `tab.settings`
  - `plan.workout`, `nutrition.save`
  - `history.root`, `history.range`, `history.heatmap`, `history.summaries`, `history.cadence`, `history.workout`, `history.schedule`, `history.reflections`, `history.empty`, `history.filter.*`
- Set inline:
  - Today: `today.glance`, `today.mode`, `today.remindersOff`, `today.completeCurrent`, `today.correctCurrent`, `today.lateNight`, `today.logLifts`, `today.captureNotice`, `today.emptyCapture`
  - Progress: `progress.glance`, `progress.insights`
  - Capture: `capture.text`, `capture.save`, `capture.saveCommitment`, `capture.saveTask`, `capture.editDetails`, `capture.cancel`
  - Other: `undo.banner`, `onboarding.continue`

UI tests run with `-ui-testing` (in-memory store, no reminder scheduling). See `AnchorUITests/AnchorUITests.swift`.
