# Change: Phase 2 — UI foundation (design system, navigation, Today)

- **Date:** 2026-12-06
- **Commit / PR:** branch `phase-2-ui-foundation`, commits `35596c8` … (see `git log 38afea7..phase-2-ui-foundation`). No PR, by your choice.
- **Status:** Implemented. Your device check (a day of normal use) is still pending.
- **Related task:** PLAN-004 (Phase 2 of PLAN-001, amendment 1)
- **Related ADRs:** ADR-001 (no schema change in this phase, so no new version)

## Why

The app had grown screen by screen: cards inside cards, five tabs, a vermillion accent, and a Today screen that buried what was happening now. Phase 2 gives the app one calm visual language, one navigation and a Today built around Now / Next / Later. Later phases (status, sleep, goals, briefing) build on these.

## What changed

- **Design system:**
  - Scandinavian–Japanese editorial: monochrome with a muted sage accent, Lato, type and hairlines instead of cards, and progressive disclosure.
  - Tokens live in `AnchorColor`, `AnchorFont` and `AnchorSpacing`. The asset `AccentColor` matches `accentStrong`.
  - The component kit is in `Theme/AnchorComponents.swift`, previewed in the Debug-only `ComponentGallery`. You approved it at the gallery gate (P2-A, P2-B).
- **Navigation:** Today · Plan · Progress · Settings.
  - Plan pushes Workout, Nutrition, Skincare and House tasks.
  - Progress is History with glance figures, and Insights is one tap away.
  - Settings became a tab.
  - Gym Start deep-links to Plan → Workout (`PlanRoute`).
- **Today:**
  - Opens with the date and mode, then glance figures (checklist, best streak) that open a detail sheet.
  - Notices by group, then Now (`AnchorNowCard`), Next and Later blocks, this part of the day's checklist, and a "Later today" fold.
  - Capture sits in a compact bottom bar.
- **Every other screen restyled** with the kit:
  - Workout, exercise history, Nutrition (charts replaced by figures), Skincare, House tasks.
  - Progress: the weight trend moved here, in a detail sheet.
  - Settings, Notifications, Insights and the editor sheets use `AnchorForm`.
  - Also capture, onboarding and the store error screen.
  - `TaskCard` was removed.
- **Platform:** deployment target raised to iOS 26. The iOS 26.0 fallbacks were removed.
- **UI tests:**
  - New `AnchorUITests` target.
  - In DEBUG builds, the `-ui-testing` launch argument uses an in-memory store and skips reminder scheduling (P2-C).
  - Five flows are covered: launch to Today, complete and undo, quick capture, switching tabs, and the reminders-off banner.
- **Accessibility:** from the QA pass at the largest text size, time blocks, segmented pickers, Settings steppers and the Skincare Active row now change layout at accessibility sizes instead of breaking words. Notices with an action keep their button reachable.

## Impact

- **Views:** all screens. New: `PlanHomeView`, `ProgressHomeView`, `ComponentGallery` (Debug only). Removed: `TaskCard`.
- **Domain:**
  - New `TodaySnapshot` (`TodayGlance`, `TodayFormat`) and `WeightTrend`.
  - Pure and unit-tested; no persistence.
- **Models / persistence:** **no `@Model`, schema or migration changes.** Same writes as before. The reviewer checked mode, late-night, checklist, periodic tasks, protein, weigh-in, skincare sync and onboarding.
- **Navigation / app lifecycle:** `DeepLinkInbox` carries a `PlanRoute` instead of a tab.
- **Project:** `project.yml` adds the `AnchorUITests` target and the iOS 26 deployment target. No entitlements, packages or network. Signing team unchanged (restored after each `xcodegen generate`).
- **Privacy:** still local-only. `-ui-testing` exists only in DEBUG builds.

## Decisions

- P2-A…P2-D, approved as recommended.
- Today adjustments you asked for: shorter block details, glance figures, spacing and hierarchy, and a compact bottom bar.
- Choices made during implementation, flagged for your review:
  - Today shows notices in three groups, each with at most one: reminders off, feedback, and one planning suggestion. The original single slot hid proposals and the reminders-off banner behind a lingering undo (found in review).
  - Nutrition shows figures instead of charts. The weight chart lives in Progress → Weight.
  - The Debug → Design gallery entry stays in Debug builds.

## Validation

- Per-step results are in PLAN-004's progress log.
- **Final:**
  - Unit tests: **178, 1 skipped, 2 failed** (the pre-existing TD-012 `CaptureInterpreterTests` cases). The phase started at 166.
  - UI tests: **5 passed**.
- **Accessibility QA:** every main screen at AX5 in dark mode, and Today at the standard size in light mode. Four problems were found and fixed (`docs/accessibility-qa.md`).
- **Reviewer agent:** no blockers. Both should-fix findings are fixed: notices hiding each other, and the weight-change wording. Three of the seven nits are fixed; the rest are noted in the plan.
- **Command:** `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath <outside repo>`
- **Not run (device check, by you):**
  1. Use the app for a normal day: Today's Now / Next / Later, completing and undoing items, capture, and the bottom bar.
  2. Gym Start from a notification opens Workout.
  3. VoiceOver on Today (reading order, hints), and Reduce Motion while completing an item.
  4. Living Alone mode with house tasks due, and two or more weigh-ins to see the weight chart.
  5. Light and dark at your usual text size.

## Risks and follow-up

- VoiceOver order and Reduce Motion are verified in source only.
- TD-012 (capture parsing) is still open. QA also showed "Morning reading 3:45am 60 min" parsed as "Morning reading 60 mi" with 30 min.
- Settings-style forms use the system font inside `Form` while custom screens use Lato. This is optional polish.
- **Merged:** Phases 0–2 were fast-forwarded into `main` locally on 2026-12-06, at your request ("Merge now"), before the device checks (P1-D had placed the merge after them). Nothing was pushed.
- Still pending: your device checks for Phases 0, 1 and 2, and D-03 (developer account, time-sensitive capability).
