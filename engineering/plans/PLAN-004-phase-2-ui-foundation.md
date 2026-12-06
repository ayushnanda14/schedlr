# PLAN-004: Phase 2 — UI foundation (design system, navigation, Today)

- **Status:** Implemented. Your device check is pending.
- **Created:** 2026-12-06
- **Approved:** 2026-12-06, by you: "Approve as recommended" (P2-A…P2-D as recommended; P2-A and P2-B still gate at the gallery step)
- **Related:** PLAN-001 amendment 1 (new phase order; D-02, D-05 and D-06 decided); brief §9 in `design_conversation.txt`; `docs/design-system.md`, `docs/ui-patterns.md`, `docs/accessibility-qa.md`, `docs/ios-guidelines.md`, `docs/product-context.md` (Today contracts 1–3); PLAN-003 (notification deep link)

## Goal

Make the app simple, calm and easy to understand, and give every later phase (status, sleep, goals, briefing) one set of components and one navigation to build on:
- a Scandinavian–Japanese editorial design system (monochrome with muted sage)
- a small component kit
- navigation of Today · Plan · Progress · Settings
- a Today screen built around Now / Next / Later

This phase changes **appearance, layout and navigation only**. Data and behavior stay the same.

**Out of scope (Phase 3):** the status control in Now (working, meeting, break…), pause/extend, and sleep settings. **Out of scope (Phase 4):** the Goals tab.

## Acceptance criteria

- [x] `docs/design-system.md` describes the editorial monochrome-and-sage system, and every color in code comes from `AnchorColor` tokens. No vermillion remains, and the asset `AccentColor` matches.
- [x] You approved the palette and components from a gallery in the simulator (light and dark) before any screen was restyled.
- [x] The tab bar is **Today · Plan · Progress · Settings**.
  - Every current screen is reachable at the destination in the map below.
  - Workout logging stays reachable in at most 2 taps from Today.
  - Gym **Start** from a notification still opens workout logging.
- [x] Today shows **Now / Next / Later**:
  - Primary actions are visible without hunting: complete, edit or reschedule, and correct the current activity.
  - The checklist, due tasks, suggestions, undo, the reminders-off banner and quick capture all still work.
  - Contracts 1–3 in `product-context.md` still hold.
- [x] Every screen uses the kit: fewer cards, consistent spacing and typography, and one accent.
- [x] The deployment target is iOS 26 and the `#available` fallbacks for iOS 26.0 are removed.
- [x] There is a UI test target. It covers launch to Today, completing and undoing a checklist item, quick capture, switching tabs, and opening Notifications from the banner.
- [x] `docs/accessibility-qa.md` passes: VoiceOver labels, the largest Dynamic Type size with no clipped primary actions, dark mode, Reduce Motion, and empty states.
- [x] **No SwiftData schema change.** Unit tests stay green, apart from TD-012.
- [ ] Device check by you: a day of normal use.

## Current state (verified 2026-12-06 on `phase-1-notifications`, `38afea7`)

- **Theme:**
  - `Theme/AnchorColor.swift` has vermillion `brand` tokens (`#B8451F` light, `#E0522E` dark), plus duplicate `isolate*` aliases.
  - `AnchorFont` uses Lato with Dynamic Type scaling (keep it; the brief allows Lato).
  - `AnchorChrome.swift` (296 lines) has surfaces, `StatusPill`, section labels, the compact action button, and the UIKit appearance in `AnchorTheme.install()`.
  - `docs/design-system.md` says vermillion and explicitly says "no sage-green".
- **Navigation:**
  - `ContentView` has 5 tabs: Today, Workout, Tasks (periodic house tasks), Nutrition (weight, trend, targets), Skincare (AM/PM routine, actives).
  - Settings is a sheet from Today's gear.
  - History is pushed from Today's clock button. Insights is pushed from Settings.
  - `DeepLinkInbox` selects a tab (`AppTab`).
- **Today** (`TodayView.swift`, 711 lines):
  - hero (day, split, mode picker)
  - reminders-off banner
  - undo/capture notice
  - pressure summary and Replan
  - proposal and suggestion cards
  - a "Now / Next / Later" schedule section
  - `SmartTodayList` (checklist by time of day, plus due tasks)
  - a gym shortcut
  - bottom bar (late-night toggle, + capture), which is a tab accessory on iOS 26
- **iOS 26 code paths:** 6 `#available` sites in `ContentView` and `AnchorChrome`.
- **Tests:** no UI test target. `AnchorAID` holds a few accessibility identifiers (`Domain/HistoryInsights.swift:104`).
- **Size:** about 4,800 lines across `Views/` and `Theme/`. The largest files are `TodayView` (711), `QuickCaptureSheet` (527) and `HistoryView` (394).

## Navigation map (D-06)

| Today's screen | New home |
|---|---|
| Today | **Today** tab (restructured) |
| Workout tab | **Plan → Workout**. Also linked from Today's gym row ("Log workout"). Notification Start goes here. |
| Tasks tab (periodic house tasks) | **Plan → House tasks**. Due ones still appear on Today. |
| Skincare tab | **Plan → Skincare** (a routine) |
| Nutrition tab (weight, trend, targets) | Logging moves to **Plan → Nutrition**; weight trend and history go to **Progress** |
| History (pushed from Today) | **Progress** tab (its root) |
| Exercise history | **Progress → Workout progression** |
| Insights (from Settings) | **Progress → Insights** |
| Settings sheet (profile, targets, mode, gym schedule, cadences, notifications, insights) | **Settings** tab. Mode also stays on Today; Insights moves to Progress. |
| Plan (new root) | Today's and upcoming timeline items, the routines above, and quick capture. Built from existing data and views only. |

## Impact

- **Direct:**
  - `Theme/*`, `Assets.xcassets/AccentColor`
  - `ContentView` (tabs), `TodayView`, `SmartTodayList`, every screen in `Views/`
  - new `Views/Plan/PlanView.swift` and `Views/Progress/ProgressView.swift` (roots that compose existing screens)
  - `DeepLinkInbox` (from a tab to a route)
  - `project.yml`: deployment target 26.0, plus a new `AnchorUITests` target
  - `docs/design-system.md` and `docs/ui-patterns.md`
- **Indirect:**
  - `AnchorApp` gets an in-memory store only when launched with a UI-testing launch argument (P2-C).
  - The notification bridge sets a route instead of a tab.
- **Persistence:** none. No `@Model` changes. UI tests run on an in-memory container, so they never touch the on-device store.
- **Dates/time:** none. Today keeps its `TimelineView(.everyMinute)` refresh.
- **Notifications/permissions/privacy:** none, beyond moving the deep-link target. Stays local only.
- **Accessibility/UX states:** this is the main risk area. Every restyled screen is checked for empty, first-launch and error states, plus Dynamic Type, VoiceOver, contrast in light and dark, and 44 pt touch targets.

## Options considered

### Order of work
- **A. Foundation, then a gallery approval gate, then navigation, then Today, then the other screens (recommended).** You approve the look once, on a gallery of real components, before many screens change. After that, each step is a reviewable commit that leaves the app working.
- **B. Redesign screen by screen, deciding the look as we go.** Rejected: the look drifts between screens and gets re-decided many times.

### Today structure
- **A. Keep the data flow (`TodayComposer`, `SmartTodayList`), rebuild the presentation (recommended).**
  - Now shows one primary item with its actions.
  - Next shows the following item.
  - Later is a compact list.
  - Checklist and due tasks sit in one "Also today" list.
  - Suggestions and the pressure summary become a single inline notice slot, so cards don't stack.
- **B. A new Today view model.** Not needed yet; Phase 3 can introduce one with the status model.

### Green palette
- **A. A deep green for text-sized accents, and a light green for washes and selected states (recommended).** Light green alone fails WCAG contrast for text and thin icons on white. So the system defines `accent` (light green, for fills and selection), `accentStrong` (a darker green for text, icons and the primary button) and `accentSoft` (a tint). The exact values are proposed in the gallery and need your approval.
- **B. Light green everywhere.** Rejected for contrast.
- **Outcome (2026-12-06 review):** superseded by your Scandinavian–Japanese direction. The foundation is monochrome with a muted sage accent; the primary button is ink, not green. The three-role contrast split (`accent` for marks, `accentStrong` for text) is kept.

## Decisions required

| ID | Decision | Recommendation | Blocks |
|---|---|---|---|
| P2-A | **Palette and components**, approved from screenshots of a debug-only component gallery in light and dark | Approve, or ask for changes, at the gate. Nothing is restyled before this. | Step 3 onward |
| P2-B | Copy in Today's empty states, and labels for the Plan and Progress roots | I propose them in the gallery and you approve them in the same gate | Steps 4–5 |
| P2-C | **UI-test launch mode:** when launched with `-ui-testing`, the app uses an in-memory, seeded container. It never applies to normal launches. | Yes. Otherwise UI tests would depend on (and could change) whatever data the simulator holds. | Step 7 |
| P2-D | Branch: `phase-2-ui-foundation` from the Phase 1 tip. Phases 0 and 1 merge into `main` locally after your device checks (P1-D). | Yes | Start |

## Implementation steps

1. **iOS 26 target.**
   - Set `deploymentTarget` to 26.0 in `project.yml`, then regenerate with the signing team preserved.
   - Remove the 26.0 fallbacks (keep the 26.1 check).
   - Run the full tests.
2. **Design system and tokens.**
   - Rewrite `docs/design-system.md` for light green: palette, contrast rules, type scale, spacing, the card policy ("group with spacing and hairlines; a card only for the one primary thing") and the component list.
   - Restructure `AnchorColor` into `accent`, `accentStrong`, `accentSoft`, neutrals and status colors. Remove the `isolate*` aliases and update `AccentColor`.
   - Add a debug-only `ComponentGallery` view, behind `#if DEBUG` and reachable from Settings in debug builds only.
3. **Component kit, then the gallery gate (P2-A, P2-B).**
   - Components:
     - button styles (primary, secondary, quiet)
     - list row with an optional trailing action
     - section header
     - one inline notice that replaces `UndoBanner` and `RemindersOffBanner` styling
     - empty state
     - status pill
     - time-block row
     - the Now card
   - Each comes with SwiftUI previews.
   - Show you gallery screenshots in light and dark. **Stop for your approval.**
4. **Navigation.**
   - New tabs Today · Plan · Progress · Settings, with Plan and Progress roots composed from existing screens per the map.
   - Settings moves from a sheet to a tab.
   - `DeepLinkInbox` becomes a route (`.workout`), and the Start test is updated.
5. **Today.**
   - Rebuild the presentation as Now / Next / Later plus "Also today", with one notice slot (undo, capture result, reminders off, pressure or suggestion; the most important one shows).
   - Keep every current action and the bottom accessory (+ capture, late-night).
   - Split `TodayView` into focused subviews; logic stays where it is.
6. **Restyle the remaining screens to the kit:**
   - Workout, House tasks, Skincare, Nutrition
   - Progress (History, Insights, exercise history)
   - Settings and Notifications
   - Onboarding, quick capture, the schedule editor and preview, suggestion sheets, and `StoreUnavailableView`
   - One commit per area.
7. **UI tests (P2-C):**
   - the `AnchorUITests` target
   - the `-ui-testing` in-memory launch
   - the flows in the acceptance criteria
   - accessibility identifiers added to `AnchorAID` where needed
8. **Close:**
   - accessibility QA pass with screenshots
   - `reviewer` agent pass
   - docs: `SYSTEM.md` shell, `MODULES.md` views, `ui-patterns.md`, `QUALITY.md`
   - change record and CHANGELOG
   - device check by you

## Validation

- Unit tests after every step. The expected baseline is 166 tests and the 2 TD-012 failures.
- UI tests (step 7 on) on `iPhone 17, OS=26.5`.
- Screenshots of every restyled screen in light, dark and the largest Dynamic Type size. You review them at the gate and at the end.
- **Not verifiable in the simulator:** feel on a real device, one-handed reach, and how the app looks next to the system UI. These are covered by the device check.

## Risks and rollback

| Risk | Mitigation |
|---|---|
| A large UI diff hides a behavior regression | Presentation only. The composers, repositories and actions stay the same. One commit per area. UI tests for the main flows. Reviewer pass. |
| You don't like the look after many screens have changed | The gallery gate comes before any screen is restyled |
| Light green has poor contrast | Use `accentStrong` for text and icons. Check contrast in the gallery. |
| Workout gets harder to reach once it's under Plan | A "Log workout" row on gym days on Today, plus the notification Start route. An acceptance criterion checks it. |
| The iOS 26 target excludes older devices | Accepted in D-02 (a personal app on an iOS 26 phone) |
| Rollback | Revert the branch. No data or schema is involved, so older builds read the same store. |

## Progress log

- 2026-12-06: approved; branch `phase-2-ui-foundation` created from `35596c8`.
- 2026-12-06, step 1: deployment target 26.0; 26.0 fallbacks and the tab-accessory environment flag removed (26.1 check kept). Tests: 166, 1 skipped, 2 failures (TD-012 only). Commit `1185214`.
- 2026-12-06, steps 2–3: green tokens (`AnchorColor`; vermillion and `isolate*` aliases removed; `brand*` renamed to `accent*`), `AccentColor` asset, `docs/design-system.md` rewritten, component kit (`Theme/AnchorComponents.swift`), debug-only `ComponentGallery`. Contrast checked by script: all text tokens ≥4.5:1 in both modes. Screenshots in [`PLAN-004-gallery/`](PLAN-004-gallery/). Gallery v1 reviewed by you: **"Request changes"**.
- 2026-12-06, design direction from you (summarised in `docs/design-system.md` → Design north star):
  - Scandinavian minimalism blended with Japanese editorial design.
  - A monochrome foundation, with muted accents used sparingly. You asked to "refine the existing sage-green palette".
  - Typography and separators over cards; glanceable statistics; progressive disclosure.

  This refines D-05 from a bright light green to a **muted sage**. Reworked to match:
  - tokens (ink, warm white and charcoal; sage, ochre and brick accents)
  - Lato Regular at large sizes, plus tracked labels
  - components without containers (Now in type, notices between hairlines, dot-and-label status)
  - new `AnchorMetric`, `AnchorMetricStrip` and `anchorDetailSheet`
  - a Stats page and a sample detail sheet in the gallery

  Contrast was rechecked by script. A Lato Light weight was not added: a new font file would need your approval. Gallery v2 screenshots replace v1 in [`PLAN-004-gallery/`](PLAN-004-gallery/). Commit `7f4aa93`.
- 2026-12-06: **P2-A and P2-B approved by you** on gallery v2: "Approve, continue". Palette, components and the proposed tab and empty-state wording are accepted.
- 2026-12-06, step 4 (navigation):
  - **Tabs:** Today · Plan · Progress · Settings, using the iOS 18+ `Tab` API.
  - **Plan:** `PlanHomeView` lists Workout, Nutrition and Skincare (routines) and House tasks, each pushed through `PlanRoute` on a `NavigationStack(path:)`. Workout, Nutrition, Skincare and Tasks no longer own a `NavigationStack`.
  - **Progress:** `ProgressHomeView` is History (with workout progression), with Insights as a toolbar link.
  - **Settings:** now a tab. The Done button and the Insights section are removed (Insights moved to Progress).
  - **Today:** its History and Settings toolbar buttons are removed.
  - **Deep link:** `DeepLinkInbox.requestedRoute` replaces `requestedTab`. Gym Start opens Plan → Workout.
  - **Workout reachability:** Today's existing "Log today's lifts" logger still logs in one tap.
  - **Deferred, with reasons:**
    - The timeline and capture on the Plan root: the capture sheet is owned by Today. That move goes with step 5/6.
    - Splitting the weight trend from Nutrition into Progress: belongs with the Nutrition restyle in step 6.
  - **Validation:** tests 166, 1 skipped, 2 failures (TD-012 only). Simulator: each tab opens, and Plan → Workout pushes and pops.
  - **Not covered by an automated test:** routing the deep link through the tabs (only the inbox write is unit-tested). Planned for the step 7 UI tests.
- 2026-12-06, step 5 (Today):
  - **Header:** the date in display type, then the split and a quiet mode menu (Mode stays on Today). It stacks at large text sizes.
  - **One notice slot,** in priority order: undo, capture result, proposed change, experiment, schedule pressure, reminders off.
    - The proposal and experiment cards became notices with "Review".
    - The experiment opens a detail sheet (`EvidenceSuggestionDetail`, replacing `EvidenceSuggestionCard`).
    - `SmartSuggestionCard` is removed.
  - **Now:** `AnchorNowCard` with progress and actions: Done, Adjust (the editor), and Not this (correction menu). The context menu keeps snooze, move and remove.
  - **Next / Later:** `AnchorTimeBlockRow`.
  - **Empty state:** the approved "Nothing planned right now" copy.
  - **Workout:** "Log today's lifts" as a row that expands the inline logger.
  - **"Also today":** `SmartTodayList` restyled with `AnchorCheckRow`. "Done earlier" and "Later today" fold away; due house tasks sit under "House".
  - **Add button:** now ink.
  - **Domain:** new `TodayTimelineItem.progress(at:)`, covered by 3 new unit tests.
  - **Logic:** none changed. Every handler, coordinator call and sheet is unchanged.
  - **Validation:** tests 169, 1 skipped, 2 failures (TD-012 only).
  - **Simulator,** on simulator data only (one commitment was added there through capture):
    - Completing a checklist item, then Undo: the notice appears, the item is restored, and the reminders notice returns.
    - Capture created a commitment that showed as Now, with progress and actions.
    - Done completed the block, with Undo offered.
    - Dark mode and the largest accessibility text size were checked; the header wrap found there is fixed.
  - **Noted for step 8:**
    - The "Running late tonight" tab accessory doesn't grow with Dynamic Type (a system container).
    - The fold chevrons use ink rather than secondary.
    - The detail strings from `TodayComposer` (e.g. "Fixed · Locked · 3:30 AM - 5:00 AM") are dense. Simplifying them changes composer output, so they're left for review.
- 2026-12-06, step 5 adjustments. You asked for all four: shorter block details, glance figures, spacing and hierarchy, and the bottom bar.
  - **Shorter details:**
    - Now reads "3:45 – 5:15 AM · 1 h 12 min left".
    - Next and Later rows show only the length ("1 h 30 min").
    - This is done in the view with the new `TodayFormat.duration` and `TodayTimelineItem.durationMinutes`. `TodayComposer` output is unchanged.
  - **Glance:**
    - Two figures under the header: Checklist "done/total" with "N left" (or "All done"), and Best streak with the item's name (or "Starts with today").
    - Tapping them opens a Checklist sheet listing each item with its streak and whether it's done.
    - Computed by the new `TodayGlance` (Domain), from the same profile items as the list.
  - **Hierarchy:**
    - 28 pt between sections, and the header and glance are grouped.
    - The Now title uses the new `AnchorFont.lead` (28 pt).
  - **Bottom bar:**
    - The late-night toggle is a compact moon label plus text. It is sage when on and exposed to VoiceOver as a toggle.
    - The add button is a 36 pt ink circle with a 44 pt hit area.
  - **Validation:**
    - Tests: 173, 1 skipped, 2 failures (TD-012 only). The 4 new tests are `TodayGlanceTests`.
    - Screenshots (`PLAN-004-gallery/today-v2-*.png`): light, dark, the largest accessibility text size, and the glance sheet. They show a Now block and a Next block added through capture on simulator data.
  - **Seen in passing, not changed:**
    - The capture notice stays until you act on it; that's existing behaviour.
    - "Morning reading 3:45am 60 min" parsed as the title "Morning reading 60 mi" with a 30 min length. This is likely the known TD-012 interpreter gap.

- 2026-12-06, step 6, area 1 (Workout):
  - **Kit:**
    - New `AnchorPageHeader` (eyebrow, heading, detail) and the `AnchorSpacing.section` token.
    - `AnchorSectionLabel` now renders as the tracked header.
    - `AnchorCompactActionButton` is now a hairline outline with a 44 pt target.
    - `anchorField` uses Lato.
  - **Workout:**
    - A page header replaces the card, and the rest-day picker is a quiet menu ("Log a makeup session").
    - One notice at a time: deload (with its action) before the Away note.
    - Exercises are separated by hairlines. The target and last sets share one line, and "Ready to increase weight" is a status dot.
    - The next-set bar sits under a hairline.
    - The rest state is `AnchorEmptyState`.
  - **Exercise history:** a page header, with rows between hairlines.
  - **Logic:** none changed.
  - **Validation:** tests 173, 1 skipped, 2 failures (TD-012 only). Checked in the simulator in light mode only (rest day, Upper A selected). No sets were logged.
  - **Remaining in step 6:** House tasks (`TasksView`, `PeriodicTaskRow`, `TaskCard`), Skincare, Nutrition (plus the weight-trend split), Progress (History, Insights), Settings and Notifications, onboarding, capture and the schedule editor, suggestion sheets, `StoreUnavailableView`.

- 2026-12-06, step 6, area 2 (Plan routines and Progress):
  - **Kit:**
    - `AnchorCheckRow` gains `detailIsAttention`; it defaults to the old behaviour.
    - `anchorHeaderOwnsTitle()` hides the small bar title when the page header repeats it. The title stays for VoiceOver and the back button.
    - `TaskCard` is removed. Its last two users, house tasks and the protein row, now use `AnchorCheckRow`.
    - `ChecklistIcon` was unused and is removed with it.
  - **House tasks:**
    - A page header with an overdue count, and rows between hairlines.
    - Empty and Away states use `AnchorEmptyState`.
    - The detail is ochre only when a task is severely overdue, as before.
  - **Skincare:**
    - Morning and Evening sections with check rows. The next step carries a quiet "Next" instead of a highlighted border.
    - The active choice is a row with a quiet menu, and the spacing warning is an attention notice.
    - Irritation is a plain toggle row.
  - **Nutrition:**
    - Targets are an `AnchorMetricStrip`, followed by the protein check row and a Weigh-in section.
    - The weigh-in shows the last logged date and weight.
  - **Weight trend split (deferred from step 4):**
    - The chart moved from Nutrition to Progress.
    - Progress opens with glance figures: Weight (latest, plus the change over 4 weeks) and Active days (12 weeks).
    - Tapping them opens a Weight sheet with the chart, the weigh-ins and a short explanation.
    - The new `WeightTrend` (Domain) is covered by 4 tests.
  - **History / Progress:** cards removed. Sections sit under tracked headers, and history rows sit between hairlines.
  - **Duplicate code:** `TodayFormat.duration` repeats `DurationFormatting.string` but without its 5-minute clamp, so both are kept. A comment explains why.
  - **Logic:** no model or store logic changed.
  - **Validation:**
    - Tests: 177, 1 skipped, 2 failures (TD-012 only).
    - Checked in the simulator, light mode:
      - Skincare, Nutrition and Progress.
      - The Weight sheet, empty state only.
      - The House tasks empty state.
  - **Not checked:**
    - House task rows (they need Living Alone mode).
    - The weight chart (it needs two or more weigh-ins; simulator data has none).
    - Dark mode and large text for these screens (step 8 QA).
  - **Seen, not changed:** Nutrition's field shows the profile weight (85.0), but Progress shows "–" until a weigh-in is logged. Profile weight isn't a weigh-in, so the glance doesn't invent one.

- 2026-12-06, step 6, area 3 (Settings, Notifications, Insights):
  - **Kit:**
    - New `AnchorForm`: a native `Form` whose rows sit on the page background with hairline separators, with no white inset cards.
    - New `AnchorFormSection`: a tracked section label and a quiet footer.
  - **Screens:** Settings, Notifications and Insights use them. Leftover system caption styles now use the Lato tokens.
  - **Controls:** steppers, pickers, toggles and the segmented mode control are unchanged and native.
  - **Logic:** none changed.
  - **Validation:**
    - Tests: 177, 1 skipped, 2 failures (TD-012 only).
    - Settings checked in the simulator, light mode.
    - Notifications and Insights not checked by screenshot (step 8 QA).

- 2026-12-06, step 6, area 4 (sheets, onboarding, store screen):
  - **Forms:** the schedule item editor, the schedule change preview and the suggestion edit sheet use `AnchorForm` and `AnchorFormSection`.
  - **Quick capture:**
    - The sheet sits on the warm page background.
    - The action bar is a hairline over the page instead of material.
    - "Save as commitment" is primary (ink), "Save as task" is secondary, and "Edit details" is quiet.
    - System fonts are replaced with Lato tokens.
  - **Onboarding:** no card, a tracked "About you" label, and a full-width ink Continue.
  - **Store unavailable:** a lighter icon and page padding. The copy and the no-reset promise (ADR-001) are unchanged.
  - **Logic:** none changed.
  - **Validation:**
    - Tests: 177, 1 skipped, 2 failures (TD-012 only).
    - Quick capture checked in the simulator, empty and with a parsed draft; it was cancelled, nothing saved.
    - Not checked by screenshot: onboarding (needs a fresh profile), the editor, the preview, the suggestion sheets, and the store screen (step 8 QA).
  - **Step 6 is complete.** `anchorSurface` is still used by `CompactGymLogger` when `showsChrome` is true. Today passes false, so no screen shows a card any more. The helper stays until step 8 confirms nothing needs it.

- 2026-12-06, step 7 (UI tests, P2-C):
  - **`LaunchMode.isUITesting`** (new, `Utilities/LaunchMode.swift`). It is Debug-only, so a release build always reports false.
    - With `-ui-testing`, `AnchorApp` opens the container in memory, seeded by the normal first-launch path.
    - `NotificationScheduler.refresh` returns at entry: it never prompts, and never adds or removes reminders.
  - **`AnchorUITests` target** in `project.yml`, added to the `Anchor` scheme's test action. The project was regenerated with the signing team restored.
  - **Flows covered** (`AnchorUITests.swift`):
    - launch → onboarding → Today
    - completing a checklist item, then Undo
    - quick capture adds a block
    - switching tabs, including Plan → Workout
    - the reminders-off banner opens Notifications
  - **Accessibility fix found by the tests:** `AnchorNotice` merged its Undo/Review button into one element. With an action it now uses `.contain`, so VoiceOver and UI tests reach the button.
  - **Identifier:** `onboarding.continue` added.
  - **Validation:**
    - Unit tests: 177, 1 skipped, 2 failures (TD-012 only).
    - UI tests: 5 run, 5 passed, 0 skipped (about 65 s).
    - Afterwards, the simulator's real Anchor data was unchanged.
  - **Notes:**
    - The full scheme test now takes about 70 s longer. For unit tests only, add `-only-testing:AnchorTests`.
    - The banner test skips itself if notifications are allowed on the simulator.
    - The checklist test opens the "Later today" fold if the current window has no items.
    - Deep-link routing through the tabs is still covered only by the unit test of the inbox write. A UI test would need a notification response, which XCUITest can't deliver.

- 2026-12-06, step 8 (QA, review, docs):
  - **Accessibility QA** at the largest text size (AX5), in dark mode, on every main screen (`docs/accessibility-qa.md`; screenshots in `PLAN-004-gallery/qa/`). Four layout problems were found and fixed:
    - Today's Next/Later rows: `AnchorTimeBlockRow` puts the time above the title at accessibility sizes.
    - Segmented pickers cut their labels off: new `.anchorSegmentedPicker()`, which becomes a menu at accessibility sizes. Used in Progress, Settings, Capture and Onboarding.
    - Settings Weight/Height steppers broke words mid-word: title and value now share one wrapping line.
    - Skincare's Active row split words: the menu now goes under the label.
  - **Reviewer agent:** no blockers. Two should-fix findings, both fixed:
    - Today's single notice slot let a lingering undo or capture notice hide proposals, experiments, pressure and the reminders-off banner for the rest of the session, a regression from Phase 1. Notices are now three independent groups (reminders off / feedback / one planning suggestion).
    - Progress said "in 4 weeks" even when the comparison weigh-in was months old. It now says "since <date>", with a new `WeightTrend` test.
  - **Nits fixed:**
    - Check rows have a "Marks as done / not done" hint again (lost on Skincare).
    - `anchorSurface` and `CompactGymLogger.showsChrome` were dead and are removed.
    - The capture UI test types a time an hour from now instead of 11:30pm, and skips near midnight.
  - **Nits left as is:**
    - The Debug → Design gallery entry shows in any Debug build. It is Debug-only by design.
    - The checklist filter is repeated in `TodayView`.
    - Workout hides the Away note while the deload notice shows.
  - **Docs:** `SYSTEM.md` (four-tab shell, UI test target, `-ui-testing`), `MODULES.md` (views by tab, theme and `LaunchMode`), `DATA_FLOWS.md` (startup, check rows), `QUALITY.md` (tests, accessibility), `docs/design-system.md`, `docs/ui-patterns.md` and `docs/accessibility-qa.md`.
  - **Validation:**
    - Unit tests: 178, 1 skipped, 2 failures (TD-012 only).
    - UI tests: 5 passed.
    - The standard text size in light mode was re-checked on Today.
    - The simulator's text size and appearance were reset. Its mode was found set to Living Alone during QA, most likely by one of my taps on the Today or Settings mode control, and was set back to Normal.
  - **Not verified:**
    - VoiceOver reading order and Reduce Motion on a device.
    - House task rows, and the weight chart with two or more weigh-ins.

- 2026-12-06, merge: at your request ("Merge now"), `main` was fast-forwarded locally from `fbd4c06` to the Phase 2 tip, bringing in Phases 0, 1 and 2 (33 commits). This came before the device checks, which P1-D/P2-D had put first. Nothing was pushed. The device checks are still pending.

## Outcome

Implemented on `phase-2-ui-foundation` and committed with no PR, by your choice. Every acceptance criterion except your device check is met. See the change record `engineering/changes/2026-12-06-phase-2-ui-foundation.md`. The plan moves to Done after your day-of-use check.
