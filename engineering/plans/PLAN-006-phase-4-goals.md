# PLAN-006: Phase 4 — Goals and interview preparation

- **Status:** Implemented (M1, M2); merged to local `main` 2026-12-06 (fast-forward to `78b131a`), at your request. The M2 review questions are decided (see Progress log). Device check pending.
- **Created:** 2026-12-06
- **Approved:** 2026-12-06, by you: "Approve, start M1" (P4-A, P4-B, P4-G, P4-H as recommended; P4-C…P4-F chosen in the discussion). Branch `phase-4-goals` from local `main`.
- **Related:**
  - PLAN-001 Phase 4 and amendment 1, which adds the Goals tab: Today · Plan · Goals · Progress · Settings.
  - Brief §3D (interview preparation and personal development), §9 navigation, §10 data model, and success criterion 6 in `design_conversation.txt`.
  - ADR-001: this plan introduces schema **V3**, and V2 must be frozen first.
  - PLAN-005: the planner, sleep window, proposals (P3-B, confirmation only) and Now actions this builds on.

## Goal

Long-term goals become part of the day instead of a list you have to remember:
- **Create a goal** (interview preparation, fitness, reading or anything else) and break it into topics and milestones.
- **Give it a weekly target**, for example "4 sessions of 60 min, mornings preferred", instead of a fixed timetable.
- **Anchor proposes where those sessions go.** It finds free time this week around sleep, commitments and what's already planned. Nothing is added until you accept (P3-B).
- **Interview preparation** gets topic-based study, revision of topics you studied a while ago, and mock interviews.
- **Missed sessions are recovered without guilt.** The week's target is what counts. Anchor offers a later slot once; it doesn't pile up a backlog or show what you missed.
- **Progress** shows each goal's week (2 of 4 sessions), topics covered and milestones.
- **Workout becomes a fitness goal**, with its schedule taken from your gym weekdays. Workout logging, sessions and set history stay exactly as they are.

## Acceptance criteria

- [x] **Schema V3** under ADR-001: V2 frozen first, lightweight changes only, a V2 fixture, and migration tests from every fixture (v0, v0-init, v1, v2). Existing data opens unchanged.
- [x] **Goals tab** between Plan and Progress. It has an empty state and a create flow, with an interview-preparation preset whose topics you can edit.
- [x] **A goal has** a title, kind, weekly target (sessions × minutes), preferred time of day, optional fixed weekdays, optional end date, topics and milestones.
- [x] **Goal planning is deterministic and tested** with a fixed clock (`GoalPlanner` tests):
  - It spreads sessions across the week's remaining days, at most one session per goal per day unless the target needs more.
  - It respects the preferred time of day, falling back to any free time.
  - It never plans inside protected sleep, a commitment or an existing block.
  - It reports what doesn't fit this week instead of overfilling a day.
  - A missed session creates no backlog. The remaining target is spread over the days left.
- [x] **Proposals only:** goal sessions reach the day through an offer you accept ("Plan this week" on a goal, and a row in Today when a session fits today and the week is behind). Accepting creates time blocks linked to the goal. Undo removes them.
- [x] **Interview preparation:** a study session can target a topic. Finishing it records when the topic was studied. Topics studied 3, 7 and 21 days ago are offered for revision. A mock interview is a session kind with a short note afterwards.
- [ ] **Progress:** this week's sessions against the target, total time, topics by state and milestones, on the goal screen and in the Progress tab. No missed counts and no red. *(M2: milestones are on the goal screen only, not in Progress's Goals section.)*
- [x] **Workout as a fitness goal:** created once on update from `GymScheduleDay` (non-rest weekdays) and `gymHour`. The Workout screen, `WorkoutSession`, `SetLog` and the gym reminder keep working unchanged.
- [x] **Unit tests** for the goal domain, planner, repository and migration. **UI tests:** create a goal from the preset and accept its proposed week; finish a topic session.
- [ ] **Accessibility QA** of the new screens: AX5, dark mode, VoiceOver labels. *(M2: AX5 and dark mode checked on the goal screens; labels set in code; no end-to-end VoiceOver run; the Today suggestion at AX5 not seen on screen.)*
- [x] Unit tests stay green apart from TD-012.
- [ ] **Device check by you.**

## Current state (evidence, verified 2026-12-06 at `a5d25fe`)

- **No goal, milestone, topic or recurrence model exists.** The only mention of "recurring" is the house-tasks copy (`TasksView.swift:46`, `PlanHomeView.swift:29`). V
- **Scheduling records** (`Models/ScheduleModels.swift`): `Activity`, `PlanTask` (estimate, deadline, priority, flexibility), `TimeBlock` (`activityID` / `planTaskID` as UUID links, `isLocked`, `provenance`) and `ScheduleChangeEvent`. Links are UUID fields, not relationships. V
- **How blocks are created:** only through Quick capture (`CaptureCoordinator`), Now's "plan the rest" (`NowActions.scheduleRest`) and the UI-test fixture. There is no screen for creating a block directly. V
- **Planner** (`Domain/PlannerEngine.swift`):
  - `propose` only moves movable blocks that collide with immovable ones.
  - `freeSlot(duration:now:occupying:tomorrow:…)` finds one free slot today or tomorrow, inside the sleep window.
  - There is no multi-day placement and no notion of a weekly target. V
- **Completion** is `ActivityCompletionEvent`, keyed by `timeBlockID` (`ActivityEventRepository.logActivityCompletion`). Done-for-now shortens the block to the actual end. So actual minutes per block can be derived. V
- **Workout:**
  - `GymScheduleDay` maps each weekday to a split; weekdays with no row are rest days (`Utilities/GymDay.swift`).
  - `NotificationPreferences.gymHour` (default 7) drives the gym reminder when no exercise block exists that day (DATA_FLOWS §6).
  - `WorkoutSession` → `SetLog` (cascade) holds logged sets. The Plan tab's Workout row opens the Workout screen. V
- **Navigation:** `ContentView.swift` has four tabs: Today, Plan, Progress, Settings. Progress hosts History plus a link to Insights. V
- **Schema:** current is `AnchorSchemaV2`, which lists the live top-level types. V1 is frozen as nested copies. Fixtures: v0, v0-init, v1 (`AnchorTests/Fixtures/`). V
- **Notification actions:** there are no study-specific actions. Goal sessions as time blocks get the existing block reminder. V
- **Discrepancy:** PLAN-001 Phase 4 says goals come "through a schema migration (V2)", and its exit says "a migration test from V1". V2 was used by PLAN-005, so this phase is V3 and must test from V2 (and the older fixtures). This plan supersedes that wording. D

## Impact

- **Direct:**
  - `Models/`: new `Goal`, `GoalTopic`, `GoalMilestone`. `TimeBlock` gains optional `goalID`, `goalTopicID` and `goalSessionKindRaw`. `AnchorSchemaV2` frozen into nested copies, `AnchorSchemaV3` added, a lightweight V2→V3 stage.
  - `Domain/`: new `GoalDomain` (kinds, weekly target, topic state, revision due dates, week progress) and `GoalPlanner` (week distribution). It reuses `PlannerEngine`'s free-interval and sleep logic, which becomes internal rather than private.
  - `Services/`: new `GoalRepository` (CRUD, linking, progress queries), `GoalCoordinator` (builds week proposals from repository data, applies and undoes them), and a one-time fitness-goal seeding step in `SeedData`.
  - `Views/`: new `Goals/` (list, goal detail, create/edit, topic list, mock-interview note). `ContentView` adds the tab. Today gets the goal-session offer row. Progress gets a goals section.
- **Indirect:**
  - `TodayComposer`: goal-linked blocks show the goal and topic as their subtitle.
  - `ProposalCoordinator` needs no change: goal blocks are ordinary movable task blocks, so existing replanning moves them.
  - `NotificationPlanner`: no change. Goal blocks get block reminders like any other block.
  - Completion (Done, Done for now): when the block has a topic, the topic's last-studied date is updated.
- **Persistence:**
  - Three new models and three optional `TimeBlock` fields: lightweight.
  - Rollback to a Phase 3 build (corrected in step 1, verified by `testRollbackToPhase3BuildAfterV3`): its first open fails, then its opener's V1 bridge opens the store by migrating it down to V1's shape, **silently dropping statuses, the sleep schedule, goals, topics, milestones and the new block fields**. V1 records survive. **Back up before the first launch**; the backup is the only way back with that data.
  - The fitness goal is created once and records that it did, so it is never duplicated. It reads `GymScheduleDay` and doesn't change it.
  - Nothing is deleted or rewritten.
- **Dates/time:**
  - "This week" is Monday to Sunday from the injected clock's calendar (`firstWeekday` from the locale, Proposed; see P4-B).
  - Revision intervals count calendar days. Sessions never cross into protected sleep.
  - Day boundaries and late-work bedtime come from `SleepWindow`, as in Phase 3.
- **Notifications/permissions/privacy:** none new. Goals and topics are local personal data. No network, no new permissions.
- **Accessibility/UX states:** empty Goals tab, a goal with no topics, a week that's already full, nothing fits, a finished goal (past its end date), AX5, dark mode, VoiceOver.

## Options considered

### Option A — Weekly target + proposed sessions as time blocks (recommended)
- A goal holds "N sessions × M minutes per week" plus a preferred time of day. `GoalPlanner` proposes concrete blocks for the days left this week. You accept them and they become ordinary `TimeBlock`s linked to the goal.
- **Benefits:** matches the brief ("distribute across available time rather than an unrealistic fixed timetable"). Reuses the planner, replanning, Now actions, reminders and completion. Progress is derived from completed blocks, so there's one source of truth.
- **Costs:** a new placement algorithm with tests. Accepted blocks can go stale if you change the target (handled: re-planning only adds what's missing).
- **Risks:** too many proposals. Mitigated: one offer row at a time in Today, and planning a week is an explicit tap.

### Option B — Full recurrence rules (RRULE-style) that generate fixed blocks
- Each goal gets a recurrence rule, and blocks are generated on a fixed timetable.
- **Why not:** this is the fixed timetable the brief warns against. It adds a rule editor, exceptions and series editing for little gain over a weekly target. The brief's `RecurrenceRule` need is met by the weekly target with optional fixed weekdays (used by the fitness goal). Recorded as a deviation from the brief's model list.

### Option C — Goals as lists only, with sessions added by hand
- **Why not:** fails "long-term goals are integrated into daily scheduling" (success criterion 6) and the Phase 4 exit ("the planner distributes goal work").

## Decisions required

| Decision | Recommendation | Status |
|---|---|---|
| **P4-A Scope of goal kinds** | One generic `Goal` with kinds: interview preparation, fitness, learning/reading, other. Interview prep adds topics, revision and mock interviews; the others use the same weekly target and milestones. | Approved 2026-12-06 |
| **P4-B Cadence model** | A weekly target (sessions × minutes), a preferred time of day (morning, afternoon, evening, any) and optional fixed weekdays. No RRULE (Option A). Weeks start on the locale's first weekday. | Approved 2026-12-06 |
| **P4-C How sessions reach the day** | Proposals only (D-04 level 2): "Plan this week" on a goal previews the sessions and adds them on Accept; Today shows one row "A 60 min DSA session fits at 7:30. Add it?" when the goal is behind for the week. Both undoable. Nothing is added automatically. | Chosen by you 2026-12-06 (recommended option) |
| **P4-D Missed sessions** | No backlog and no "missed" counts. A session whose time passed without completion simply doesn't count; the week's remaining target is re-spread over the days left. If you missed one, Today offers a later slot once; if you ignore it, it goes away. A new week starts clean. | Chosen by you 2026-12-06 (recommended option) |
| **P4-E Topics and revision** | Topic states: not started, learning, revise, confident (you set "confident"). Finishing a session on a topic records it. A topic is offered for revision 3, 7 and 21 days after it was studied, unless confident. Mock interview is a session kind with an optional note afterwards (how it went, what to work on). | Chosen by you 2026-12-06 (recommended option) |
| **P4-F Workout migration** | A "Fitness" goal is created once from your gym weekdays (fixed weekdays) and `gymHour` (preferred time). Its sessions are exercise blocks, so the existing gym reminder ("10 min before the first exercise block") applies. `GymScheduleDay` stays the split source and the Workout screen is unchanged. Changing gym weekdays in Settings updates the goal's fixed weekdays. Nothing is deleted. | Chosen by you 2026-12-06 (recommended option) |
| **P4-G Navigation and Progress** | Goals tab between Plan and Progress (already decided in amendment 1). The Plan tab keeps the Workout row for logging. Progress gains a "Goals" section above History with each goal's week. | Approved 2026-12-06 |
| **P4-H Dead fields** | Leave TD-013 and TD-016 fields alone in V3, to keep this migration purely additive. | Approved 2026-12-06 |

**Discussion 2026-12-06:** you chose the recommended option for P4-C (goal button + Today row), P4-D (no backlog, offer once), P4-E (fixed 3, 7, 21 days) and P4-F (fitness goal from gym days). P4-A, P4-B, P4-G and P4-H still need your approval with the plan. The plan was approved later the same day (see Approved).

The interview-preparation preset's topic list is **Proposed**: arrays and strings, linked lists, trees and graphs, dynamic programming, system design basics, system design practice, behavioural stories, and mock interviews. You can edit or remove any of them. I don't know your actual interview timeline or focus (Unknown); the preset asks for an optional target date.

No new ADR is needed: V3 follows ADR-001, and its amendment section gets one line when it ships. If you reject P4-C in favour of automatic placement, that changes D-04 and needs an ADR first.

## Implementation steps

Two milestones. **M1** (steps 1–4) has no UI change and can be reviewed on its own through tests. **M2** (steps 5–9) adds the screens.

1. **Schema V3.** Freeze V2 into `AnchorSchemaV2` nested copies (ADR-001 rule 2). Generate the v2 fixture with the existing generator before any model change. Add `Goal`, `GoalTopic`, `GoalMilestone` and the optional `TimeBlock` fields as V3, with a lightweight V2→V3 stage. Migration and rollback tests from v0, v0-init, v1 and v2.
2. **Goal domain** (`Domain/GoalDomain.swift`, pure): kinds, `WeeklyTarget`, preferred time windows, topic state and revision due dates, week bounds, and `GoalWeekProgress` from completed blocks. Tests.
3. **GoalPlanner** (`Domain/GoalPlanner.swift`, pure): given goals, the week's remaining days, occupancy per day and the sleep policy, propose sessions. Rules from the acceptance criteria. Tests with a fixed clock, including late-work evenings, a full week, two goals competing, fixed weekdays, and a missed session.
4. **Repository and coordinator** (`GoalRepository`, `GoalCoordinator`): CRUD with soft delete, linking blocks, progress queries, building a week proposal from real data, apply and undo, topic study on completion, and the one-time fitness-goal seeding. Tests with the in-memory store.
5. **Goals tab**: list with empty state, create/edit with the interview preset, goal detail (week progress, Plan this week, topics, milestones). Kit components only.
6. **Today**: the goal-session offer row (P4-C/P4-D), goal and topic subtitles on goal blocks, and the mock-interview note after Done.
7. **Progress**: the goals section.
8. **Workout link**: the fitness goal's detail links to the Workout screen; Settings gym weekdays keep the goal in step.
9. **QA and close**: UI tests, AX5, dark mode, VoiceOver labels, gallery, reviewer agent, docs (PERSISTENCE, MODULES, DATA_FLOWS, QUALITY, ADR-001 amendment line, change record, plans index).

## Validation

- `xcodebuild test -project Anchor.xcodeproj -scheme Anchor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'`, with DerivedData outside the repo. Expected: everything passes apart from the two TD-012 `CaptureInterpreterTests`.
- New tests: `SchemaMigrationTests` (v2 fixture and V3), `GoalDomainTests`, `GoalPlannerTests`, `GoalRepositoryTests`, `GoalCoordinatorTests`, and two UI tests.
- Simulator, in-memory launch: create a goal from the preset, plan the week, finish a session, check progress, the Today offer row, AX5 and dark mode.
- **Cannot be verified here:** your real store opening V3 on device, and a real week of use. Both are part of your device check.

## Risks and rollback

- **Schema change on your device.** Additive only, tested from all fixtures. Back up before the first launch. A Phase 3 build would open the migrated store only by dropping V2 and V3 records (see Persistence). This build's opener no longer takes the V1 bridge for V2-or-later stores.
- **Too much proposing.** One offer at a time in Today; planning a week is your tap. If it still feels noisy, the Today row can be turned off per goal.
- **Fitness goal and gym weekdays drift apart.** The goal reads them; Settings writes both. A test covers it.
- **Planner placement feels wrong** (e.g. a study session right after a meeting). The preferred-time rule and the 15-minute gap after commitments (`BufferPolicy.minimumGapMinutes`) apply; any bad placement is still only a proposal.
- **Scope.** If M2 grows, the Progress section (step 7) can move to a follow-up without breaking the rest.
- **Rollback:** the branch is merged only after your approval. Code rollback before merge is a branch delete; after the first device launch, data rollback needs the backup.

## Progress log

- 2026-12-06, M1 (steps 1–4), branch `phase-4-goals`:
  - **Step 1, schema V3:**
    - The v2 fixture (`AnchorTests/Fixtures/AnchorStore-v2.store`) was generated from a clean checkout of `main` (825dbb3) before any model changed.
    - V2 is frozen as nested copies in `Models/AnchorSchemaV2.swift` (29 models; the reviewer diffed them against 825dbb3: identical).
    - V3 adds `Goal`, `GoalTopic`, `GoalMilestone`, the optional `TimeBlock.goalID` / `goalTopicID` / `goalSessionKindRaw` and the optional `ActivityCompletionEvent.note` (for the mock-interview note, P4-E), with a lightweight V2→V3 stage.
    - **Found and fixed: the V1 bridge could drop newer data.** The bridge infers a lightweight migration down to V1's shape. Any open failure on a V2 or V3 store would have sent it there and lost statuses, the sleep schedule and goals. `AnchorStoreOpener.mayUseV1Bridge` now allows the bridge only for stores whose entities are all V1's (store metadata), so other failures show the error screen as before. A Phase 3 build has no such guard (see Persistence).
    - Tests: `testV2StoreMigratesToV3`, `testEveryOlderFixtureOpensAsV3`, `testOnlyPreV2StoresMayUseTheV1Bridge`, `testRollbackToPhase3BuildAfterV3`; the V1→V2 test is kept and now runs through to V3.
  - **Step 2, goal domain** (`Domain/GoalDomain.swift`): kinds, preferred times (wall-clock hours, so daylight-saving days don't shift them), weeks from the calendar's first weekday, revision at 3/7/21 days, topic states, and `GoalWeekProgress` (lapsed sessions don't count and leave no backlog).
  - **Step 3, `GoalPlanner`:** spreads sessions to the days farthest from the goal's other sessions, one per day until the target needs more, preferred time then any time, the 15-minute gap around taken time, starts rounded to 5 minutes, unfit reported. Topics go to sessions in time order.
  - **Step 4, store:** `GoalRepository` (goals, topics, milestones, progress, the fitness goal) and `GoalCoordinator` (week plan from real data, apply all-or-nothing, undo).
  - **Implementation decisions** (within the approved plan):
    - A goal session is a `.task` block owned by the goal's `Activity` (`activityID`, no plan task), so Today, the replanner, reminders, Now actions and completion treat it like other planned work. `createTimeBlock`, `TodayComposer`, `NotificationScheduler` and `NotificationActionRouter` accept that owner; a fitness goal's activity is exercise, so the gym reminder follows its sessions.
    - When a topic was studied is **derived** from completed sessions that target it, not stored, so undoing a completion undoes the study (one source of truth).
    - `Goal.preferredStartMinute` (optional): the fitness goal uses your gym hour, so accepting its week keeps the gym reminder at that time.
    - For the fitness goal, a workout logged in the Workout screen (at least one set) marks that day's session done; an unplanned training day counts as a session of its own (P4-F, matching how the gym reminder counts training).
    - The fitness goal is also created on a fresh install, since seeding creates the gym schedule.
  - **Reviewer agent:** two high findings (planning the rest of a goal session failed; removing a goal's only session deleted the goal's activity) and five medium ones (rollback wording, workouts not counting, the gym reminder moving, topics repeating, V1 test coverage removed) are fixed, with tests. Also fixed: all-or-nothing apply, daylight-saving hours, a wind-down past midnight. Left for M2: editing a goal session's title in Today renames the goal's activity but not the goal (step 6 handles goal blocks in Today); the last day of the week can take several sessions when the target needs them (product check at M2 QA); an all-rest gym schedule leaves the fitness goal on its old weekdays.
  - **Found: `isDeleted` reads are unreliable in Swift code** (TD-019). The goal code reads the sync status, as the schedule repository does.
  - **Validation:** full `xcodebuild test` (iPhone 17, iOS 26.5): 311 tests (304 unit, 7 UI); 308 passed, 1 skipped (fixture generator), 2 failed (TD-012 `CaptureInterpreterTests`, known). One earlier full run had `testSwitchingTabs` time out opening Plan; it passed alone twice and in the final run (flaky, no screen changed in M1).
  - **Simulator store:** the test host opened your simulator store, so it now has goal tables. Checked read-only: no goals, the same 3 activities and 3 blocks, so your Away-mode data is unchanged. *Corrected in M2:* it was opened by an uncommitted draft of V3, not the committed one (see M2).

- 2026-12-06, M2 (steps 5–9), branch `phase-4-goals`:
  - **Step 5, Goals tab:** `Views/Goals/` (`GoalsHomeView`, `GoalDetailView`, `GoalEditorView`, `GoalWeekPlanSheet`, `GoalFormat`), between Plan and Progress (`AppTab.goals`, `tab.goals`).
  - **Step 6, Today:** goal sessions show kind and topic (`TodayTimelineItem.goalContext`); one goal suggestion in the planning notices (`GoalCoordinator.todayOffer`), after a replan proposal and before experiments and pressure; `SessionNoteSheet` after Done on a mock interview; `UndoToken.Kind.goalSessions`.
  - **Step 7, Progress:** `GoalsProgressSection` above History (`HistoryView(showsGoals:)`).
  - **Step 8, Workout link:** the Fitness goal's screen links to Workout; changing the gym split in Settings calls `ensureFitnessGoal`.
  - **Implementation decisions** (within the approved plan):
    - "Not now" hides a goal's suggestion until tomorrow, kept in `@AppStorage("goalOffer.dismissed")` (`GoalOfferDismissals`, tested). Goal IDs only, on the device.
    - `AnchorNotice` gets a second, quieter action; `AnchorButtonStyle` gets a `tint`.
    - A goal session's title is the goal's: the schedule editor shows it read-only and a session edit never renames the goal's activity (fixes M1 L1).
    - Adding a suggestion plans it again first; if the slot changed, nothing is added and the new suggestion shows.
    - Goals list and detail call the store in `body`, as `HistoryView` does, with `@Query` only to observe changes.
  - **Found and fixed during validation:** the new closure property on `AnchorNotice` captured every trailing closure, so no notice action (Undo included) rendered. The existing UI tests caught it; the secondary properties now come before `action`.
  - **Reviewer agent:** no high findings. Fixed: stale suggestion (re-planned on Add, refreshed on return to the app), M1 L1, a possible crash deleting a topic in the editor, two actions at AX5, button tints ("Not now" quieter, "Delete" red), "Plan this week" after the target date, the empty "This week" header, the note UI-test race, a UI test for a topic session.
  - **Review questions, decided by you 2026-12-06:**
    1. **All gym days set to Rest** (M1 L6): "Pause it". The Fitness goal is paused while the gym schedule has no training day and comes back when one returns. Implemented as derived (`isRestingFitnessGoal`, nothing stored), so a pause you set yourself is never undone; it isn't planned or suggested, and Goals shows "Paused while every gym day is Rest". Tested.
    2. **Seeded Fitness goal and Today suggestions:** "On, like other goals". No change.
    3. **Overloaded day:** "Overload first, no offer". `todayOffer` returns nothing while today has schedule pressure (tight or oversubscribed), so the pressure notice shows instead. Tested.
    4. **"Offers a later slot once" (P4-D):** "Until Not now or Add". The suggestion stays, with its time moving later, until you answer it; "once" means one suggestion per goal per day, not one showing. No change.
  - **Also left:** L5 (the last day can take several sessions when the target needs them) for your device check; the note sheet only follows Done (not Done for now or a notification action), and undoing a completion removes its note.
  - **Development simulator store:** it was migrated at 18:19 by an uncommitted draft of V3 (topics then stored study counts; no start minute). The committed V3 (18:44) has a different model hash, so opening fails with "unknown model version"; the bridge guard refuses it and the app shows the error screen. Checked read-only: unchanged (0 goals, 3 activities, 3 blocks, 1 profile). Devices only get committed versions. Repairing it needs your OK.
  - **Validation:** full `xcodebuild test` (iPhone 17, iOS 26.5): 321 tests (311 unit, 10 UI); 317 passed, 1 skipped, 3 failed (2 TD-012; `testSwitchingTabs`, which passed alone twice). Simulator in-memory launch: gallery 01–04 (Today with a goal session, Goals list and goal screen in dark; goal screen in light at AX5). Your simulator's appearance and text size were restored (dark, large).
  - **After your decisions:** full run 323 tests (313 unit, 10 UI); 320 passed, 1 skipped, 2 failed (TD-012).

## Outcome

_(Filled at Done, after the open questions and your device check.)_
