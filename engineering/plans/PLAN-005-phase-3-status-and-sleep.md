# PLAN-005: Phase 3 — Status, interruptions and sleep-protected replanning

- **Status:** Done (device check pending: you)
- **Created:** 2026-12-06
- **Approved:** 2026-12-06, by you: "Approve as recommended" (P3-A…P3-G as recommended, including P3-F). Branch `phase-3-status-sleep` from local `main`.
- **Related:**
  - PLAN-001 Phase 3 (amendment 1: old Phase 2 plus the Now status control and quick actions) and D-04.
  - Brief §3B, §3C and §5, and test scenarios 1–6 and 14 in `design_conversation.txt`.
  - ADR-001: this plan introduces schema V2.
  - PLAN-004: the Today Now / Next / Later layout and kit.
  - TD-005 (clock), TD-012, TD-014.

## Goal

When the day doesn't go to plan, Anchor should say what to do now, and protect sleep instead of the original timetable:
- **Status in one or two taps** from Now: working, meeting, studying, exercising, break, travelling, running late, unavailable, or custom. It is recorded with when it started and ended.
- **Quick actions on Now:** extend, pause and resume, and "done for now" (partial completion, e.g. 45 of 120 min).
- **Sleep is a hard constraint:**
  - target bedtime, wake time, minimum sleep, and a wind-down buffer
  - after late work, sleep moves later and tomorrow morning adjusts, instead of a forced early wake-up
- **Replanning reacts** to a status, an extension or a partial completion. It reports **what doesn't fit** and proposes moving it to a real free slot, today or tomorrow. It ignores trivial changes, so the day stays stable.
- **Changes are still proposals.** Nothing moves without your Review, Accept or Undo (D-04: confirmation only, level 2).

## Acceptance criteria

- [x] **Schema V2**, as ADR-001 requires (step 1):
  - V1 frozen first.
  - Lightweight changes only.
  - A migration test from the V1 fixture and the older fixtures.
  - Existing data opens unchanged.
- [x] **Sleep schedule in Settings** (step 2) (bedtime, wake time, minimum sleep, wind-down):
  - Defaults come from today's bedtime reminder setting on first launch after the update.
  - The bedtime reminder follows it, with one source of truth.
- [x] **The planner uses the sleep window** (step 3) instead of the fixed 6:00–23:00 day, and never proposes anything inside it.
- [x] **Now has a status control.** One tap opens it, a second sets the status. Occupying statuses ask "until about?" with chips (30 min, 1 h, 2 h, Not sure).
- [x] **Now has Extend (+15, +30), Pause / Resume and Done for now.** Each is undoable and recorded with actual times.
- [x] **Each of these can produce a proposal:** setting an occupying status, extending, resuming after a long pause, or a partial completion with time left.
  - The proposal lists moves and anything that doesn't fit.
  - Deferred items go to a free slot tomorrow after wake time, not to the same clock time.
- [x] **Stability** (step 4): no proposal for shifts under 15 minutes, and items already moved today aren't moved again without a new trigger.
- [x] **Brief scenarios 1–6 and 14 pass as deterministic engine tests** (step 4; overrun and "still working" use exception occupancy until M2's status and Extend produce it) with a fixed clock: early finish, overrun, meeting extends, still working, competing activities, deadline at risk, sleep schedule changed.
- [x] **UI tests:** set a status, then undo it; extend Now.
- [x] **Accessibility QA** of the new controls at AX5, in dark mode and with VoiceOver labels (labels checked in code; a VoiceOver run is part of the device check).
- [x] Unit tests stay green apart from TD-012.
- [ ] **Device check by you.**

## Current state (evidence, verified 2026-12-06 at `9ef35f3`)

- **Planner** (`Domain/PlannerEngine.swift`):
  - It acts only when a movable block overlaps an immovable one.
  - Its window is `PlanningPolicy.dayStartHour` 6 to `dayEndHour` 23 (`Planning.swift:22-25`). `AvailabilityCalculator` reserves `sleepBufferMinutes` 45 before 23:00.
  - `deferredSlot` puts deferred items at **the same clock time tomorrow**, without checking tomorrow's blocks (`PlannerEngine.swift:140-148`).
  - There is no stability rule. V
- **Bedtime** exists only as `NotificationPreferences.bedtimeHour/Minute` (22:30), used for the wind-down reminder (`NotificationPlanner.swift:232`). The planner doesn't read it. There is no wake time and no minimum sleep. V
- **Reporting what's happening:**
  - Today's "Not this" menu records an `ActivityCompletionEvent` of kind `.corrected` with `CurrentActivityKind` values: not this, cleaning, outside, something else (`ActivityEventRepository.swift`, `RoutineDomain.swift:8`).
  - It has no duration, has no effect on planning, and lists no statuses from the brief. V
- **Interruptions:**
  - `DayException` (with a "Work ran late" preset, 90 min) and hard `ScheduleConstraint`s are immovable occupancy for `ProposalCoordinator.makeProposal`, created through Quick capture. V
  - `TimeBlock` has no actual or paused times. Completion is an event. V
- **Undo** for schedule shifts and proposals exists (`UndoCoordinator`: `.scheduleShift`, `.proposal`). V
- **Schema:** `AnchorSchemaV1` lists the 27 live models, with no stages yet (`Models/AnchorSchema.swift`). ADR-001 requires freezing V1 before V2. V
- **Tests:** `PlannerEngineTests` (6), `ProposalCoordinatorTests`, `AvailabilityCalculatorTests` and `SchemaMigrationTests` with fixtures. V

## Impact

- **Direct:**
  - `Domain/`: `PlannerEngine`, `Planning`, `AvailabilityCalculator`, and new `SleepWindow` and status types.
  - `Models/`: a new `StatusEvent` and a new `SleepSchedule`.
  - `AnchorSchema` (V1 frozen, V2 added).
  - `Services/`: `ProposalCoordinator`, a new `StatusRepository`, `SeedData` (backfill), `NotificationPlanner` (bedtime from the sleep schedule).
  - `Views/`: `TodayView` Now area, a new `SleepSettingsView` under Settings.
  - Kit additions if needed: a status sheet and duration chips.
- **Indirect:**
  - The pressure summary on Today.
  - Notification refresh after status and extend actions; block reminders follow moved blocks, as they already do.
  - History: status events appear as entries.
  - Insights (observations may count statuses later; not in this phase).
- **Persistence:**
  - Two **new** models only. Existing models are untouched: the bedtime fields stay, now read through the sleep schedule. That is lightweight under ADR-001.
  - The existing on-device store migrates V1 → V2 with no data rewritten.
  - First-launch backfill creates `SleepSchedule` from the current bedtime setting.
  - Rollback (verified in step 1): a Phase 0–2 build still opens a V2 store and keeps every V1 record. Only V2-only records (statuses, the sleep schedule) are lost (`testRollbackToV1BuildKeepsV1RecordsAndDropsV2OnlyRecords`).
- **Dates and time:**
  - Sleep crosses midnight: the window runs from tonight's bedtime to tomorrow's wake time.
  - The day boundary for "today's" statuses stays local midnight.
  - Every new path uses the injected `AnchorClock` (TD-005).
  - DST nights are tested.
- **Notifications, permissions, privacy:** no new permissions, still local-only. The bedtime reminder time is derived as bedtime − wind-down; it is still offered as a reminder you can turn off.
- **Accessibility and UX states:**
  - The status control and chips meet 44 pt and the accessibility-size layout rules (`docs/ui-patterns.md` §18).
  - Status is spoken in the Now element.
  - Empty state: when there's no current block, the status control still shows ("What are you doing?").
  - First launch: sleep defaults are editable in Settings only, not in onboarding, to keep onboarding short. Proposed.

## Options considered

### Status storage

- **A — New `StatusEvent` model in V2 (recommended).**
  - Fields: kind, custom title, start, expected end (optional), end (optional), linked time block (optional), and the usual id and sync fields.
  - Status gets clean start and end semantics for replanning and history.
  - It is lightweight (a new entity). The cost is the V2 ceremony.
- **B — Reuse `ActivityCompletionEvent`** with new `kind` and `actualKind` raw values. No schema change.
  - It has only `occurredAt`, with no end or expected end, so durations would be inferred from the next event.
  - An older build reads unknown kinds as `.completed` (`ActivityCompletionEvent.kind` falls back to `.completed`), which would count statuses as completions.
  - Rejected.

### Sleep settings storage

- **A — New `SleepSchedule` model (recommended).**
  - Fields: bedtime, wake time, minimum sleep minutes, wind-down minutes.
  - Backfilled from `NotificationPreferences.bedtimeHour/Minute`.
  - The bedtime reminder then reads the sleep schedule, so there is one source of truth. The old fields stay in the store unused and are logged as debt, like TD-013.
- **B — Add fields to `NotificationPreferences`.** Also lightweight, but sleep is a planning input, not a notification preference. Mixing them was what kept the planner blind to bedtime.

### Partial completion, extend and pause

- **A — Edit the `TimeBlock` times and record events (recommended).**
  - Extend moves `endAt` (undo through the existing `.scheduleShift`).
  - Done for now sets `endAt` to now, records a completion with actual minutes on the status, and offers to schedule the rest.
  - Pause and Resume record a Break status; Resume offers to extend by the paused time.
  - No new `TimeBlock` fields are needed.
- **B — Add `actualStart` and `actualEnd` to `TimeBlock`.** More precise, but it changes a core model that the planner, capture and notifications all read. Not needed yet.

### Replanning trigger

- **A — Reuse `ProposalCoordinator` (recommended).**
  - Status and extension become occupancy blocks, the same way exceptions do now.
  - The engine gains a sleep window, stability rules and a "doesn't fit" result.
  - Proposals still show in Today's planning notice and the existing preview.
- **B — A new re-planner.** Duplicates the existing engine and its undo path.

## Decisions required

| ID | Decision | Recommendation | Blocks |
|---|---|---|---|
| P3-A | **Schema V2** with two new models, `StatusEvent` and `SleepSchedule` (status Option A, sleep Option A). V1 is frozen first and old bedtime fields are kept unused. | Approve | Step 1 |
| P3-B | **D-04, automation level:** every change stays a proposal you confirm. No auto-apply in this phase. | Approve (level 2). Opt-in auto rules can come later. | Steps 4–6 |
| P3-C | **Status list and which statuses occupy time.** Working, meeting, studying, travelling and unavailable occupy time until their "until about?" estimate. Exercising occupies time and completes a matching gym block. Break pauses the current block. Running late shifts the next item. Custom asks for a title and occupies time. "Not sure" means one hour, re-asked when it runs out. | Approve, or edit the list | Step 5 |
| P3-D | **Sleep defaults:**<br>- Bedtime: your current bedtime reminder (22:30), and the reminder fires at bedtime − wind-down.<br>- Wake time: 07:00.<br>- Minimum sleep: 7 h.<br>- Wind-down: 45 min, the current planner buffer.<br>- After late work, sleep shifts later by up to 90 min, and wake time moves only if the minimum sleep is otherwise lost. | Approve, or give your values | Step 2 |
| P3-E | **Stability threshold:** 15 min, and one move per item per trigger | Approve | Step 4 |
| P3-F | **Also in V2: TD-014**, a separate on/off for block reminders (one boolean on `NotificationPreferences`, lightweight) | Optional, recommended since V2 happens anyway | Step 1 |
| P3-G | **Two milestones**, committed separately:<br>- **M1** (steps 1–4): engine plus sleep, mostly invisible except Settings.<br>- **M2** (steps 5–8): status and Now actions.<br>A screenshot gate on the status control before M2's UI is built. | Approve | — |

## Implementation steps

**M1: sleep-protected engine**

1. **Schema V2:**
   - Freeze V1 by copying the 27 definitions into `AnchorSchemaV1`.
   - Add `AnchorSchemaV2` with the V1 models plus `StatusEvent` and `SleepSchedule` (plus P3-F if approved), and a lightweight stage V1→V2.
   - Generate a V1 fixture and add migration tests from v0, init and V1.
   - Verify: tests, and a launch on the simulator with existing data.
2. **Sleep schedule:**
   - Pure `SleepWindow`, computed from the schedule plus "work ended at" (it crosses midnight; covers late-work shift and minimum sleep).
   - Backfill from the bedtime reminder in `SeedData`.
   - `NotificationPlanner` reads bedtime from it.
   - `SleepSettingsView` under Settings.
   - Verify: unit tests for the window (DST and midnight included), plus the notification planner tests.
3. **Engine:**
   - The usable window becomes wake time to bedtime − wind-down, from `SleepWindow`.
   - `deferredSlot` uses the first fit in tomorrow's free time after wake.
   - The proposal gains `unfit: [PlanChange]` ("doesn't fit") and wording.
   - Verify: engine tests.
4. **Stability and scenario tests:** add the threshold and the once-per-trigger rule, and write brief scenarios 1–6 and 14 as deterministic `PlannerEngine` and `ProposalCoordinator` tests. **M1 commit.**

**M2: status and Now actions**

5. **Status model in services:**
   - `StatusRepository`: start, end, current, undo.
   - Statuses become occupancy in `ProposalCoordinator`.
   - "Not sure" re-asks.
   - Notification refresh after changes.
   - Verify: repository and coordinator tests.
6. **Now actions in services:**
   - Extend (+15/+30), Pause/Resume and Done for now, each with undo tokens.
   - The remainder offer for a partial completion.
   - Verify: tests.
7. **UI:**
   - A status control in Now (one tap opens a sheet, a second picks the status). Chips appear for statuses that occupy time.
   - Extend, Pause and Done for now in Now's actions.
   - "Doesn't fit" shown in the proposal preview.
   - The sleep window shown in Later ("Wind-down 23:15").
   - **Screenshot gate with you before finishing.**
8. **QA and close:**
   - UI tests (status and undo, extend), the AX5 / dark / VoiceOver pass, and the reviewer agent.
   - Docs: PERSISTENCE (V2), DATA_FLOWS (status, replanning), MODULES, QUALITY, and ADR-001 notes.
   - Change record and CHANGELOG. **M2 commit.**

## Validation

- `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath <outside repo>`. Unit-only runs use `-only-testing:AnchorTests`.
- **New tests:**
  - `SleepWindowTests`
  - Scenario tests: brief 1–6 and 14
  - `StatusRepositoryTests`
  - Now-action tests
  - V2 migration tests
  - Two UI tests
- **Simulator:**
  - Existing data still opens after the V2 migration (your real simulator store, read-only check).
  - Status, extend and pause flows.
  - AX5 and dark mode.
- **Device (you):** a normal day using the status control, plus one late-work evening to see the sleep-protected proposal.
- **Can't be tested automatically:** how proposals feel over a real irregular day. That is the device check.

## Risks and rollback

- **The V2 migration fails on a real store.** Mitigations:
  - Lightweight changes only.
  - Fixture tests from every known store shape.
  - `StoreUnavailableView` never deletes data.
  - Rollback: revert the commits before the device opens V2. After that, an older build can't open the store (ADR-001 trade-off). Back up the device first: the app has no export yet, so use an iOS backup.
- **Proposal churn.** Mitigated by the stability rules, confirmation-only (P3-B), and scenario tests.
- **Status fatigue: too many taps.** One-tap open, defaults on the chips, and "Not sure".
- **Sleep math across midnight and DST.** Pure `SleepWindow` with an injected clock and explicit DST tests.
- **Scope.** This is the largest phase so far, so the milestones are committed and checked separately (P3-G).

## Progress log

- 2026-12-06, step 1 (schema V2):
  - **V1 fixture first:** `AnchorTests/Fixtures/AnchorStore-v1.store`, generated with the V1 schema before any model changed.
  - **V1 frozen:** the 27 definitions were copied unchanged into `Models/AnchorSchemaV1.swift` (nested in `AnchorSchemaV1`). The frozen `UserProfile` keeps its `SyncableRecord` conformance because its methods call `markDirty`.
  - **V2:**
    - New `StatusEvent`: kind, custom title, start, expected end, end, block ID.
    - New `SleepSchedule`: bedtime, wake time, minimum sleep, wind-down, maximum late shift.
    - `NotificationPreferences.blockRemindersEnabled`, default on (P3-F / TD-014). It is honoured by `NotificationPlanner`, with a "Planned blocks" toggle in Notification settings.
    - A lightweight V1→V2 stage.
  - **Found and fixed: older store shapes.**
    - With two versions, SwiftData refuses a store that matches neither ("Cannot use staged migration with an unknown model version"). The first build's 20-model store failed; under the V1-only plan it used to open.
    - New `AnchorStoreOpener` (used by the app and the tests): if the staged open fails, it opens once through `AnchorV1BridgePlan` (V1 only, exactly what Phase 0–2 builds did), then retries the full plan.
    - It never deletes anything. If both opens fail, the error screen shows as before.
  - **Tests:**
    - `testV1StoreMigratesToV2`.
    - `testInitCommitStoreOpensThroughBridge`.
    - `testRollbackToV1BuildKeepsV1RecordsAndDropsV2OnlyRecords`.
    - The schema count test now covers V1 = 27 and V2 = 29.
  - **Simulator store:** unit tests run inside the app, so the first test run opened your simulator store with V2, earlier than planned. Checked read-only with sqlite afterwards:
    - The new tables exist, and block reminders defaulted to on.
    - The profile, the 3 activities (Deep work ×2, Reading), the timeline blocks and the 25 exercises are intact.
    - A copy is in the session scratchpad.
  - **Validation:** unit tests 180, 1 skipped, 2 failures (TD-012 only). Migration tests 7 of 7 pass.
- 2026-12-06, step 2 (sleep schedule):
  - **Pure model:** `Domain/SleepWindow.swift`.
    - `SleepPlan` gives one night's protected window (`night(of:workEndsAt:)`) and the plannable part of a day (`plannableDay`, from wake to wind-down).
    - Late work moves bedtime by up to the cap. Past the cap the wind-down is shortened instead, and bedtime never comes before work ends. The wake time moves only to keep the minimum sleep.
    - Durations are real time, so DST nights come out right. A bedtime before noon counts as the early hours after the evening.
  - **Storage:** `SeedData.ensureSleepSchedule` creates the single schedule once. Its bedtime is copied from the existing bedtime reminder setting, so your choice carries over. `SleepSchedule.plan` clamps stored values (minimum sleep at least 4 h).
  - **One source of bedtime:** the bedtime reminder now fires at wind-down start (bedtime − wind-down): **21:45 instead of 22:30 with the defaults** (P3-D). `NotificationSettingsView` no longer has its own bedtime picker; it shows the wind-down time and links to Sleep. The old `NotificationPreferences` bedtime fields stay in the schema, unused (debt, like TD-013).
  - **UI:** Settings → Sleep (`SleepSettingsView`): bedtime, wake time, minimum sleep, wind-down, late-work shift, and the wind-down time. Checked in the simulator at the standard size: it showed the backfilled 22:30–07:00, 7 h, 45 min, and 21:45.
  - **Tests:** 14 new. `SleepWindowTests` (11: normal night, late work within and past the cap, wake moving for minimum sleep, work past the cap, early work end, bedtime after midnight, wind-down wrap, Europe/London spring-forward night, plannable day, late start after late work), plus 2 seed tests (backfill once from the reminder, clamping) and 1 scheduler test (reminder fires at wind-down).
  - **Validation:** unit tests 194, 1 skipped, 2 failures (TD-012 `CaptureInterpreterTests` only).
- 2026-12-06, step 3 (engine):
  - **Window:** `PlanningPolicy` now carries the `SleepPlan`. The engine and `AvailabilityCalculator` plan from wake time to wind-down (07:00–21:45 by default) instead of 06:00–23:00. The old fixed 22:00 "quiet hours" occupancy and the separate 45-min sleep buffer are gone; wind-down replaces both. In practice the default evening ends at 21:45 instead of 22:00, and mornings start at 07:00 instead of 06:00. The "tight" threshold is now the gap plus wind-down (45 min by default, same as before).
  - **Sleep is immovable:** last night (until wake) and tonight are "Sleep" blocks, so a flexible item planned inside them is moved out.
  - **Late evenings:** an evening commitment that runs past wind-down moves tonight's bedtime (P3-D) and so tomorrow's first slot. Only commitments that start before bedtime plus the late-shift cap count, so an early flight tomorrow doesn't move bedtime. The coordinator passes the real end time, without the 15-min padding.
  - **Deferral:** first fit in tomorrow's free time after wake, avoiding tomorrow's blocks, exceptions and hard constraints, and items deferred earlier in the same proposal. It used to use the same clock time tomorrow without looking.
  - **Doesn't fit:** `PlanProposal.unfit` lists items with no slot today or tomorrow. The wording adds "X doesn't fit today or tomorrow." Accept leaves them alone. The preview lists them under "Doesn't fit" and hides Apply when there is nothing to apply. Full UI is step 7.
  - **Choices made during implementation, flagged for review:**
    - When nothing fits after the conflict, the engine now takes the latest free slot before it instead of the earliest slot of the day. So "Read 22:00" moves to 20:30, not to the next free minute in the morning.
    - Moves to an earlier time say "earlier today" instead of "later today", in the reason and in the preview.
  - **Refactor:** `ProposalCoordinator` builds today's and tomorrow's inputs through one helper. `ScheduleRepository.sleepPlan()` reads the live schedule, or the defaults.
  - **Tests:** 12 new. `PlannerEngineTests` +9 (sleep item moved earlier, nothing lands in sleep, tomorrow's first free slot, late evening moves tomorrow's start, early flight ignored, unfit, deferred items don't stack, later bedtime keeps an item, combined wording). `AvailabilityCalculatorTests` +1 (window is wake to wind-down). `ProposalCoordinatorTests` +2 (stored schedule sets the limit; deferral avoids tomorrow's stored commitment). Existing planner, availability and capture tests pass unchanged.
  - **Validation:** unit tests 206, 1 skipped, 2 failures (TD-012 only).
- 2026-12-06, step 4 (stability and scenarios), **M1 complete**:
  - **Threshold (P3-E):** `PlanningPolicy.minimumShiftMinutes` = 15. A move shorter than that is dropped and the item stays put. Deferrals are never "small".
  - **Once per trigger (P3-E):** `PlanningHistory.movedAt` holds when each block was last moved by an accepted proposal today (from `ScheduleChangeEvent`s with the proposal reasons). Such an item is only moved again if something it overlaps changed after that move. `PlanningBlock.changedAt` carries the `updatedAt` of the block, exception or constraint behind it, and tonight's sleep carries the sleep schedule's `updatedAt`. `AvailabilityCalculator.occupancyBlocks` now keeps the source's id and change time when clipping. A side effect: after Undo, the item is not proposed again until something changes.
  - **Deadlines (needed for scenario 6):** the engine never places a task so that it ends after its deadline. If the first slot after the conflict is too late, it tries before the conflict. If nothing works today or tomorrow, the item is unfit, worded "X no longer fits before its deadline." Ties in priority now go to the earlier deadline.
  - **Scenarios:** `ReplanningScenarioTests` (11 tests, coordinator and store with a fixed clock):
    - 1, finishing early: nothing is proposed.
    - 2, overrun: the next item moves; a 10-minute overrun is ignored.
    - 3, meeting extends: Gym moves; after Undo it isn't proposed again; a second extension moves it again.
    - 4, still working: the 19:00 workout goes to tomorrow 07:00, or to 08:00 after work until 23:30 with an 8 h minimum.
    - 5, competing: the high-priority task gets the remaining slot and the other is deferred.
    - 6, deadline: the item moves before the call; with no room before the deadline it is reported.
    - 14, sleep changed: an earlier bedtime moves the evening item out of wind-down, and a second change moves it again; a later bedtime proposes nothing.
    - Overrun and "still working" are written as day exceptions, which is the occupancy M2's status and Extend will create.
  - **Tests:** 13 new (11 scenarios, 2 engine stability tests).
  - **Validation:** full suite. Unit tests **219, 1 skipped, 2 failures** (TD-012 `CaptureInterpreterTests` only). UI tests **5 passed**.
- 2026-12-06, step 5 (status in services), M2 started ("Start M2"):
  - **`Services/StatusRepository.swift`** (an extension on the store, like the activity events):
    - `startStatus` ends any open status and starts the new one. "Until about?" sets the estimate; `nil` is "Not sure", an hour.
    - Also `endCurrentStatus`, `extendCurrentStatus` ("still going", from now once the estimate has passed), `currentStatus` and `fetchStatuses(overlapping:)`.
    - Each action returns a `StatusChange`, and `undoStatusChange` reverses exactly that: it deletes what was started, reopens what was ended, restores the old estimate, and removes a logged completion. `UndoToken.Kind.status` carries it.
    - Every write refreshes notifications.
  - **Re-ask:** `currentStatusNeedsCheckIn()` is true when an open status's estimate has run out. That is how "Not sure" is re-asked after its hour, and it does the same for any estimate. No schema field was needed.
  - **P3-C details:**
    - Exercising against a block whose activity is Exercise logs that block as done (undo removes it).
    - Running late now counts as busy time (`StatusKind.occupiesTime`), so the next item is *proposed* later. That is "shifts the next item" under P3-B's confirmation rule.
    - A break is not busy time (Pause, step 6).
    - A custom status keeps its trimmed title.
  - **Planning:** statuses that occupy time are busy from their start to their end, or to their estimate (at least until now) while open. They get the same 15-min gap as commitments and keep their own title ("This overlaps Working"). They also count for late evenings and for the stability rules: extending a status is a new trigger.
  - **Tests:** `StatusRepositoryTests`, 14.
  - **Validation:** unit tests 233, 1 skipped, 2 failures (TD-012 only).
- 2026-12-06, step 6 (Now actions in services):
  - **`Services/NowActions.swift`**, all through the existing repositories, with no model changes (option A):
    - **Extend:** moves the block's end, recorded as "Extended".
    - **Pause:** a Break status against the block.
    - **Resume:** ends the break and returns the paused minutes, for the UI to offer as an extension.
    - **Done for now:** ends the block now, logs it done for the time actually spent, and returns the minutes left.
    - **Schedule the rest:** a new block for the same task or activity in the first free slot after now, today or else tomorrow after wake, never past the task's deadline. Your tap is the confirmation.
    - Each returns a `NowActionChange`, and `UndoToken.Kind.nowAction` reverses it exactly: the block's times, the logged completion, the status, and the created block.
  - **Planning:** an extended block you are in the middle of is taken time, so the next item is proposed later instead of the extended one being moved. Only an in-progress block extended today counts.
  - **Engine:** `PlannerEngine.freeSlot` (first free slot today, then tomorrow, with the sleep and deadline rules) and `ProposalCoordinator.slotForRemainder`.
  - **Tests:** `NowActionsTests`, 9.
  - **Validation:** unit tests 242, 1 skipped, 2 failures (TD-012 only).
- 2026-12-06, step 7, part 1 (status control), **at the screenshot gate (P3-G)**:
  - **`Views/StatusSheet.swift`:**
    - `StatusLine` sits at the top of Now. It reads "What are you doing? · Set", or the status with "Since 3:20 PM · until about 4:20 PM" and "Change". Once the estimate runs out it asks "Still going?" with +30 min and Done.
    - `StatusSheet` puts an "Until about?" chip row (30 min, 1 h, 2 h, Not sure; Not sure selected by default) above the status list. One tap on a status sets it, so it takes two taps from Today, or three to pick a duration.
    - "Something else" asks for a name. An open status can be ended from the sheet.
  - **`TodayView`:** a `@Query` of open statuses drives the line. Writes go through `StatusRepository`. Each action registers an Undo ("Now: Working") and refreshes the proposal.
  - **Bug found in the simulator and fixed:** Today's `TimelineView` time is the start of the minute, so a status set seconds later was hidden by a start-time check. That check is removed; statuses never start in the future.
  - **Gate screenshots:** `engineering/plans/PLAN-005-gallery/` 01–03 (in-memory `-ui-testing` launch, dark, standard size). Your real simulator data is in Away mode, where Today hides the schedule and so the status line; it was not changed.
  - **Seen, to revisit:** the selected estimate chip is faint in dark mode.
- 2026-12-06, **gate approved**. The user answered "Approve, continue" to "Approve the status control design?".
- 2026-12-06, step 7, part 2 (Now actions, offers, wind-down):
  - **Adjust becomes a menu** (`today.adjustCurrent`): Add 15 min, Add 30 min, Pause, Done for now, then "Edit or move…" (the old editor).
    - Each action registers an Undo and refreshes the proposal.
    - Nothing else moves by itself (P3-B).
  - **Offers** (`NowOffer`, shown first in the planning notice, id `today.nowOffer`) only act when you tap them:
    - After Resume from a pause of 5 min or more: "Add the 20 min you paused to X?" (Add).
    - After Done for now with 5 min or more left: "59 min of X left. Plan it for later?" (Plan it).
  - **Pause** shows as "On a break · Paused since 3:47 PM" with a Resume button (`today.status.resume`).
    - A pause under a minute reads "Resumed", not "Resumed after 0 min".
  - **Wind-down row** in Later (`today.windDown`), shown until wind-down starts.
    - It reads "Wind-down · Bed 10:30 PM · up 7:00 AM", or "Bed X, later after a late finish" when work runs past wind-down.
    - It comes from `ProposalCoordinator.tonight(now:)`, which counts late commitments and statuses.
  - **Chip fix:** a selected choice chip gets an `accentStrong` outline (`anchorChoiceChip`). This fixes the faint chip noted at the gate.
  - **Found in the simulator and fixed:** Plan it booked the rest at the same minute you stopped, and the message read "Sun, 3:47 PM".
    - The rest now starts at least `ProposalCoordinator.remainderGapMinutes` (30) after now, via a new `notBefore` on `PlannerEngine.freeSlot`.
    - The message says "today at 4:21 PM" or "tomorrow at …".
    - New test: `testTheRestStartsLaterNotStraightAway`.
  - **UI test fixture:** `-ui-testing-current-block`, Debug only. It works only together with `-ui-testing` and its in-memory store. `UITestFixtures.addCurrentBlock` adds "Focus block" from 30 min ago to 60 min from now.
  - **UI tests:**
    - `testSetAStatusThenUndo` (set Working for 1 h, then Undo back to "Status not set").
    - `testExtendNowThenUndo` (Add 15 min confirms with Undo).
  - **Screenshots:** gallery 04–08 (Now with the wind-down row, the Adjust menu, paused, the Done for now offer, the rest planned). In-memory launch, dark, standard size.
  - **Validation:** 250 tests (243 unit + 7 UI), 247 passed, 1 skipped, 2 failed (TD-012 `CaptureInterpreterTests` only).
- 2026-12-06, step 8 (QA and close):
  - **Accessibility pass** (AX5, light and dark, labels from code). Results and screenshots 09–13 are in `docs/accessibility-qa.md`.
    - **Fixed:** at accessibility sizes the status line stacks "Change" under its text, and the estimate chips become a 2×2 grid, so the selected "Not sure" stays visible.
    - **Fixed:** Adjust's hint now matches its menu.
    - **Logged:** TD-017 (undo notice, onboarding title).
  - **Reviewer agent** on the M2 diff. Fixed, each with a test where it is logic:
    - **High:** Undo left the Now offer on screen, and tapping it could double-book the rest. Undo now clears the offer, and so does a status change (an ignored offer used to hide proposals).
    - Resume offered the paused time to whatever was current, not to the paused item. `resume()` now returns the paused block, and the offer appears only if that item is still in Now (`testResumeReportsWhichItemWasPaused`).
    - Done for now while paused left the break open. It now ends it, and Undo reopens it (`testDoneForNowWhilePausedEndsTheBreakAndUndoReopensIt`).
    - Undoing Extend left the block locked as taken time. It now counts as extended only while its latest change is the extension (`testUndoingExtendMakesTheItemMovableAgain`). This also removes the midnight cut-off.
    - Plan it could still book the rest at the minute you stopped late in the evening (the planner's fallback slot). `freeSlot` now refuses a slot before `notBefore` and tries tomorrow (`testTheRestGoesToTomorrowWhenTooLittleIsLeftToday`).
    - `NowActionError` has readable messages, and a failed undo restore is logged instead of ignored.
  - **Not fixed, for you to decide (finding 5):** a status set while an item is in Now is recorded against that item, but the planner still treats the item as movable, so "Working" during "Focus block" can propose moving Focus block. It's only a proposal (P3-B holds), and moving is right when the status replaces the item ("In a meeting" during Focus block). Options: leave it, never move the item a status names, or move it only for statuses other than Working, Studying and Exercising.
  - **Other review notes logged:** TD-018 (a forgotten open status pushes bedtime). `testExtendNowThenUndo` checks the notice, not the restored end; the unit test covers that.
  - **Validation:** 254 tests (247 unit + 7 UI), 251 passed, 1 skipped, 2 failed (TD-012 only).
  - **Docs:** PERSISTENCE (V2, bridge, fixtures, rollback, writers), MODULES, DATA_FLOWS (§7 updated, §11 status, §12 Now actions), QUALITY (test inventory), ADR-001 amendment, `docs/accessibility-qa.md`, debt register, change record, CHANGELOG, plans index.

- 2026-12-06, **decision on review finding 5.** Asked "When you set a status while an item is in Now, should Anchor propose moving that item?", you answered "Only if it replaces it".
  - `StatusKind.continuesCurrentItem` is true for Working, Studying and Exercising. While such a status is open against a block, that block is fixed for planning, and what comes after it moves instead.
  - Meeting, Travelling, Running late, Unavailable and Something else may still propose moving the item (always as a proposal, P3-B).
  - Tests: `testWorkingOnTheItemInNowKeepsItAndMovesWhatComesNext`, `testAMeetingDuringTheItemInNowCanMoveIt`. Full suite: 256 tests (249 unit + 7 UI), 253 passed, 1 skipped, 2 failed (TD-012 only).

## Outcome

- **Delivered:** schema V2 with frozen V1 and a V1 bridge, the sleep schedule and protected window, a planner that works inside it and stays stable, the status control, Now actions with offers, and the wind-down row. Change record: `engineering/changes/2026-12-06-phase-3-status-and-sleep.md`.
- **Differs from the plan:**
  - Done for now logs a completion for the time spent; it doesn't create a status.
  - The rest of a partly done item starts at least 30 minutes after you stop.
  - The undo notice and onboarding at AX5 were left as TD-017 (they predate Phase 3).
- **Decided after review (finding 5):** a status that continues the item in Now (Working, Studying, Exercising) keeps that item in place; one that replaces it can still propose moving it.
- **Debt:** TD-014 resolved; TD-016, TD-017, TD-018 added.
- **Pending:** your device check (a normal day with the status control, one late-work evening, a VoiceOver pass in Now). Back up the device first: the first launch migrates to V2.
