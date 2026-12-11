# PLAN-018: Experience pass (Roadmap 2, phase G)

- **Status:** Done 2026-12-12, merged into `main` (52a0b8c). One device check still open: the Live Activity (you).
- **Created:** 2026-12-11
- **Approved:** 2026-12-11, "Approve as recommended" (P18-A…F as recommended; P18-A only after the step 10 spike passes)
- **Related:** [ROADMAP-2](ROADMAP-2-assistant-and-mom.md) phase G; PLAN-004 (design system and kit); PLAN-005 (Now actions); PLAN-012 (wake check, sleep question); ADR-001 (schema); D-03 (paid Apple account, still open).

## Goal

Make Anchor feel like something you want to open, and make it reachable without opening it.

1. **Today in one tap.** One card says what to do now, with one obvious button. Everything else is one tap or a swipe.
2. **Feedback you can feel.** Finishing something animates and taps. Numbers and rings move when they change.
3. **One voice.** Every notification and screen sounds like the same warm, direct person.
4. **Anchor outside the app.** Shortcuts and the Action button first; then widgets and a Live Activity on the lock screen.

No new data is collected. Nothing leaves the phone.

## Acceptance criteria

**M1: Today**
- [x] Today shows one primary card (Now) with one primary button. *Add 15 min* and *Pause* are visible buttons, not inside a menu.
- [x] A checklist row, a periodic task and a timeline row can each be completed with one tap or one swipe.
- [x] `TodayView.swift` is split into section files. No file in the split is over about 300 lines. Behavior is unchanged except the agreed screens.
- [x] All existing UI tests pass with their identifiers unchanged, or changed only where the gallery you approved changes the screen.

**M2: Motion and voice**
- [x] Completing an item plays a short animation and a haptic. Progress lines and counts animate when they change.
- [x] With Reduce Motion on, nothing moves; changes cross-fade or appear at once. Haptics stay.
- [x] A copy guide exists (`engineering/COPY.md`), and every notification title, body and action follows it.

**M3: Shortcuts** (no new target, no new capability)
- [x] App Intents exist for *Going to bed*, *I'm up*, *Start workout* and *Log status*. They appear in Shortcuts and can be put on the Action button. *(Shortcuts list verified in code; the Action button is not checked on a device.)*
- [ ] Each one does exactly what the in-app button does, through the same store function, and can be undone in the app. *(Partly met, ruling 2026-12-11: same store functions, yes. Going to bed and I'm up have no undo in the app; instead, Going to bed does nothing before tonight's wind down, and I'm up does nothing earlier than 2 h before the alarm.)*

**M4: Lock screen and home screen** (needs decisions P18-A and P18-B)
- [x] A Live Activity shows the current block or status with time remaining, on the lock screen and Dynamic Island. *(Simulator lock screen verified; Dynamic Island and the buttons not yet seen on your phone.)*
- [x] A home-screen widget shows Now and Next. A lock-screen widget shows this week's goal progress. *(You, 2026-12-11: "added the widgets, they look good".)*
- [x] The SwiftData store has not moved, and no extension opens it. *(ADR-002; checked in the final review; your data stayed in place on the phone.)*
- [ ] Device check by you: widgets update after a change in the app; the Live Activity starts, counts down and ends. *(Widgets: done. Live Activity: open; you'll test it later.)*

**Every milestone**
- [x] Checked at the largest text size, in dark mode and with VoiceOver. Full suite ends `** TEST SUCCEEDED **`. *(iOS's accessibility audit runs on Today at the largest text size in light and dark, as a UI test; VoiceOver itself not used on a device. Suite: see Outcome.)*

## Current state (evidence)

- **Verified:** `Anchor/Views/TodayView.swift` is 1,239 lines with 43 state/query/environment properties, 6 sheets and one confirmation dialog. Sections are marked (Header, Glance, Notice slot, Morning, Now/Next/Later, Workout, Status, Now actions, Goal offer).
- **Verified:** the Now card (`AnchorNowCard`, used at `TodayView.swift:639`) has a *Done* button, an *Adjust* menu (Add 15, Add 30, Pause, Done for now, Edit) and a *Not this* menu. Two of its three controls are menus.
- **Verified:** animation APIs are used in 3 files only (`AnchorComponents.swift`, `QuickCaptureSheet.swift`, `GoalEditorView.swift`). `Haptics` has one function, `light()`, called 14 times. Reduce Motion is read in 2 places.
- **Verified:** the kit (`Anchor/Theme/AnchorComponents.swift`) has 15 components. The debug gallery (`ComponentGallery`, launched with `-anchor-gallery <page>`) has 5 pages: Palette, Controls, Today, Stats, Copy.
- **Verified:** there is no widget, Live Activity or App Intent code. `project.yml` has three targets (app, unit tests, UI tests). There is no entitlements file.
- **Verified:** the store is opened once, in `AnchorApp.init`, at SwiftData's default location, through `AnchorStoreOpener.open`.
- **Verified:** store functions the intents can call already exist: `goToBed()` and `logBedtime(at:)` in `StatusRepository.swift`; `ensureWorkoutSession(splitDay:notes:)` in `LocalSwiftDataStore.swift`; the wake-check answer goes through `NotificationActionRouter`; status and Now actions through `StatusRepository` and `NowActions`.
- **Verified:** notification copy lives in `NotificationPlanner.swift` (about 20 title/body sites) and `NotificationPlanning.swift` (action titles).
- **Documented (Apple docs):** `Activity.request` works only while the app is in the foreground. A `LiveActivityIntent` is launched in the app's process without opening the app.
- **Documented (Apple forum, DTS answer):** App Groups work with a free Personal Team for a widget.
- **Unknown:** whether a button in a Live Activity runs in the app's process on iOS 26. Forum posts disagree. The spike in step 10 settles it.
- **Unknown:** whether your free account provisions the app group and a second App ID on your phone. Only a device install shows this.
- **Unknown:** how often the widget can refresh in practice. WidgetKit budgets reloads.

## Impact

- **Direct:** `TodayView.swift` (split into files under `Anchor/Views/Today/`), `AnchorComponents.swift` (Now card actions, completion animation), `Haptics.swift`, `ComponentGallery.swift`, `NotificationPlanner.swift` and `NotificationPlanning.swift` (copy only). New: `Anchor/Intents/`, and for M4 a widget extension target, a small snapshot writer and a Live Activity controller.
- **Indirect:** `AnchorUITests` (identifiers on Today), `NotificationPlannerTests` (asserted strings), the briefing views (shared rows).
- **Persistence:** no schema change. The store stays where it is. M4 adds a small JSON snapshot file in the app-group container, rewritten by the app; it is a cache and can be deleted at any time without loss.
- **Dates/time:** the snapshot and the Live Activity carry absolute dates. The widget must show "nothing planned" rather than a stale block once the block's end has passed.
- **Notifications/permissions/privacy:** no new permission prompt. M4 adds the App Groups capability and the `NSSupportsLiveActivities` Info.plist key. The snapshot holds block titles and times, so it is personal data on disk; it stays in the app's own group container on the device. Lock-screen widgets and the Live Activity show block titles on a locked phone: this is the point, but it is a privacy trade-off you should accept knowingly.
- **Accessibility/UX states:** every new control needs a label and a 44-point target. Widgets need an empty state ("Nothing planned") and a first-launch state ("Open Anchor"). The Live Activity needs VoiceOver text for the countdown.

## Options considered

### How the widget gets its data

**Option A: the app writes a small snapshot file (recommended).**
The app writes "now, next, goal progress" as JSON into the app-group container whenever the plan changes, then asks WidgetKit to reload. The widget only reads that file.
- The SwiftData store never moves and only the app opens it. No migration risk.
- The widget is as fresh as the app's last run. Background refresh already runs and can rewrite it.

**Option B: move the store into the app-group container and open it from the widget.**
- The widget could compute fresh data itself.
- It means moving your real store to a new location, and two processes opening it under a staged migration plan. That is the riskiest thing this app could do to your data. Not chosen.

### How lock-screen buttons act

**Option A: Live Activity shows state; buttons are added only if the spike proves they run in the app (recommended).**
If the spike shows a button runs in the app's process, add *Done* and *+15* using the same `NowActions`. If not, the Live Activity is display-only and a tap opens Anchor on the Now card.

**Option B: promise buttons now.** Not chosen: it would force Option B above if the buttons run in the extension.

### Order

**Option A: Today → motion and voice → shortcuts → lock screen (recommended).** The first three need nothing new from Apple or from you, and you feel them the same day. The lock-screen work carries the unknowns, so it goes last, behind a spike.

**Option B: lock screen first.** Bigger "always around" win, but it starts with the riskiest part and may stall on the free account.

## Decisions required

| # | Decision | Recommended | Status |
|---|---|---|---|
| P18-A | Add a widget extension target and the App Groups capability (new target, new entitlements file, second bundle ID `com.ayushnanda.Anchor.Widgets`) | Yes, but only after the step 10 spike passes on your phone | Approved 2026-12-11 |
| P18-B | Show block titles on the lock screen (widget and Live Activity) | Yes | Approved 2026-12-11 |
| P18-C | Widget data by snapshot file; the store does not move | Option A | Approved 2026-12-11 |
| P18-D | Order of milestones | Today → motion and voice → shortcuts → lock screen | Approved 2026-12-11 |
| P18-E | Gallery stop: I build the new Today and the motion in the debug gallery and send you screenshots and a short screen recording; I wire nothing into the app until you say OK | Yes | Approved 2026-12-11 |
| P18-F | Scope of the copy pass: notifications and Today now; other screens as they are touched | Yes | Approved 2026-12-11 |

No ADR is needed for M1–M3. If P18-A is approved, I will write a short ADR for "extensions never open the store" before M4 starts.

## Implementation steps

**M1: Today**
1. Split `TodayView.swift` into section views under `Anchor/Views/Today/`, moving code without changing it. Verify with the existing UI tests alone.
2. Gallery: new Now card (primary button, visible *Add 15* and *Pause*, *More* for the rest), one-tap and swipe completion on rows. Light, dark, largest text size.
3. **Stop for your OK on the gallery (P18-E).**
4. Wire the approved design into Today. Update UI tests.

**M2: Motion and voice**
5. Completion animation and haptics in the kit (`AnchorCheckRow`, `AnchorNowCard`, `AnchorProgressLine`, `AnchorMetric`), each with a Reduce Motion path. Add `Haptics.success()` and `Haptics.selection()`.
6. Write `engineering/COPY.md` (who is speaking, rules, ten before-and-after examples). **Stop for your OK on the guide.**
7. Apply it to notification strings and Today. Update the tests that assert strings.

**M3: Shortcuts**
8. App Intents in the app target for *Going to bed*, *I'm up*, *Start workout*, *Log status*, plus an `AppShortcutsProvider`. Each calls the existing store function with a fresh context and triggers a notification refresh. Unit tests call `perform()` against an in-memory store.
9. Full suite, one review, docs. M1–M3 can ship here even if M4 never happens.

**M4: Lock screen and home screen** (only with P18-A)
10. **Spike on your phone**, on a throwaway branch: an empty widget target with the app group, a Live Activity with one button that logs its process name. It answers the three Unknowns. I report the result before any real M4 work; if the free account refuses the app group, M4 stops and waits for D-03.
11. Snapshot writer in the app (written after each refresh and each Today change) and a decoder shared with the widget. Tests for encoding, staleness and the empty state.
12. Widgets: Now/Next (small and medium), goal progress (lock screen). Gallery screenshots first, then your OK.
13. Live Activity: started when you start or resume a block in the app, or from the *Start* intent; ends at the block's end or on *Done*. Buttons only if the spike allowed them.
14. Full suite, one whole-branch review, docs, change record.

Steps 1, 5, 8 and 11 can each be verified on their own.

## Validation

- Command: `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'`. A run passes only if it ends `** TEST SUCCEEDED **`.
- Step 1 is checked by the existing 15 UI tests with no test changes.
- New tests: one UI test per new one-tap flow; Reduce Motion paths by unit-testing the animation choice; `perform()` of each intent; snapshot encode/decode and staleness.
- `project.yml` changes in M4 need `xcodegen generate`; I will restore `DEVELOPMENT_TEAM` afterwards and show the generated diff.
- **Cannot be run in the simulator:** the Action button, Siri phrasing, the free-account provisioning of the app group, real widget refresh budgets, and the Dynamic Island on your model. These are device checks for you.

## Risks and rollback

- **The split changes behavior by accident.** Step 1 moves code only and is gated by the existing UI tests. Rollback: revert one commit.
- **You don't like the new Today.** That is what the gallery stop is for; nothing is wired before your OK.
- **Motion makes the app feel busy, against the calm principle.** Animations are short (under 0.4 s), one per action, and off under Reduce Motion.
- **Copy changes break string-asserting tests.** Expected; they are updated in the same step.
- **The free account refuses the app group, or the second App ID counts against a weekly limit.** The spike finds out before any real work. M1–M3 do not depend on it.
- **A stale widget shows a block that has ended.** The snapshot carries end times and the widget's timeline has an entry at each end time that switches to the next item or the empty state.
- **Lock-screen titles are visible to anyone holding the phone.** Decision P18-B; can be switched to "hide titles when locked" later.
- **Signing.** M4 adds a target and entitlements. I will not change the team or the app's bundle ID.

## Progress

- 2026-12-11, M1 (steps 1–4) done: Today split, one-tap Now card and Next rows.
- 2026-12-11, M2 (steps 5–7) done: completion motion and haptics; copy guide approved ("Yes, apply it") and applied to notifications and Today. The undo line says "Moved X to tonight/tomorrow/30 minutes later", not the new clock time.
- 2026-12-11, M3 (steps 8–9) done: four Shortcuts intents on one shared container; docs in DATA_FLOWS §16, PERSISTENCE, MODULES. Milestone review fixes merged (b937bfa).
- Full suite at f1075a4 on iPhone 17: 485 unit (1 skipped) + 21 UI, `** TEST SUCCEEDED **`. Fix merge b937bfa: all unit tests green on its branch; UI tests not re-run.
- M4 (steps 10–14): the spike (`spike/plan-018-widgets`, never merged) builds and runs in the simulator. The app-group file is written and read back, and the Live Activity shows on the lock screen. Its button wrote nothing in the simulator. Device check 2026-12-11 on the user's iPhone 14 Pro (free account): the app group and the extension's App ID were provisioned, and the widget wrote to the group folder. Live Activity buttons run in the app's process, and iOS launches the app in the background when it isn't running. The user's data stayed in place. Widget refresh timing is still being measured.
- 2026-12-11, widget gallery (07–09) approved: "Yes, wire them in". This includes widget text that stops growing at the largest standard text size.
- 2026-12-11, the user: "start the lock screen work". P18-A is in effect. ADR-002 (extensions never open the store) recorded.

## Outcome

Done 2026-12-12. All four milestones shipped and were merged into `main` with PLAN-019 (merge `52a0b8c`, pushed in `9f26afa`).

- **Built:** a split, one-tap Today; completion motion and haptics that respect Reduce Motion; the copy guide (`COPY.md`) applied everywhere; four Shortcuts (Going to bed, I'm up, Start workout, Log status); a widget extension with Now/Next and goal widgets that read only a snapshot file (ADR-002); and a Live Activity with Done and +15.
- **Tests:** the last full suite run on `main` (`e8014dd`, iPhone 17, iOS 26.5) passed with 642 unit tests (1 skipped) and 29 UI tests, `** TEST SUCCEEDED **`. Close-out added an accessibility audit of Today (`45b23ac`), which passes in light and dark at the largest text size.
- **Your decisions:** M3's undo rule was replaced by guards (ruling 2026-12-11, above). The widget text before the app's first open stays "Nothing planned right now" (you, 2026-12-12: "Keep it as is").
- **Still open:** your phone check of the Live Activity (Dynamic Island, countdown, Done and +15, ending). You said you'll test it later; anything it turns up becomes a fix.
- **Not done:** VoiceOver walked through on a device; the Action button on a device.
- **Change record:** [2026-12-12](../changes/2026-12-12-experience-pass.md).
