# PLAN-001: Adaptive execution roadmap

- **Status:** Approved (direction only)
- **Created:** 2026-12-06
- **Approved:** 2026-12-06. The user replied "Approve, plan Phase 0". This approves the direction and phase order. Decisions D-01…D-07 stay open and are taken when their phase starts. No phase implementation is approved.
- **Related:** product brief in `design_conversation.txt` (ChatGPT conversation, 2026-12); baseline `engineering/architecture/*` (verified at `8da4ee3`); `docs/product-context.md`; `docs/smart-scheduling.md`; TD-001…TD-011

- **Amended:** 2026-12-06 (amendment 1, below). The user asked to do the UI/UX improvements before the remaining phases, "so that all the succeeding changes will be aligned with the updated UI". They then chose these answers to the questions about it: order "Redesign next, split", D-05 "Light green", D-06 "Today·Plan·Progress·Settings", D-02 "Raise to iOS 26".

This is a **roadmap plan**. Approving it approves the direction, the phase order and the decisions in §5. It does **not** approve implementation of any phase. Each phase gets its own `PLAN-NNN` with impact analysis, and needs its own approval.

---

## 1. Goal

Anchor should turn from a tracker into a personal execution system for a user whose work schedule is erratic. It should:

1. Answer "what should I be doing right now?" at a glance.
2. Remind dependably and interactively. The user can report "still working" or "starting gym" from the notification, and the day re-plans.
3. Adapt the remaining day to reality while protecting sleep and fixed commitments.
4. Fit long-term goals (interview prep first, gym second) into the time that is actually available.
5. Surface important Microsoft Teams activity in a morning briefing, and escalate genuinely urgent items within what the platforms allow.
6. Look and feel simple, calm and intuitive.

User pain behind this, quoted from the brief: notifications "weren't consistent and so wasn't i".

## 2. Where the brief and the existing app already agree (V = verified in code)

Much of the brief is already present, at least in a basic form. The work below should extend this code, not rewrite it.

| Brief asks for | Already in code | Gap |
|---|---|---|
| Activities, flexible tasks, fixed events, time blocks, deadlines, priorities, durations, constraints | `Activity`, `PlanTask` (duration, deadline, earliestStart, preferredStart, priority, flexibility, status), `TimeBlock` (locked, provenance), `ScheduleConstraint` (hard/soft), `DayException` (V) | No recurrence rules, dependencies, splittable tasks, min/max duration, or estimated-vs-actual duration |
| Deterministic, explainable replanning | `PlannerEngine`, `AvailabilityCalculator` (pressure, buffers), `ProposalCoordinator` with apply/undo, `ScheduleChangePreview` (V) | Not driven by status reports or interruptions. Sleep is not a protected constraint. Nothing reports what doesn't fit. |
| "What am I doing now", correctable | `CurrentActivityOverride`, `ActivityCompletionEvent` (planned vs actual) (V); product contract 3 in `docs/product-context.md` (D) | No first-class one-tap status (working / meeting / running late …), and no actual start, end or pause times |
| Interactive notifications | Categories with done / snooze / view; `NotificationActionRouter`; outcome history (`NotificationEvent`, `ActionEvent`) (V) | Only three generic actions. The "done" action completes periodic tasks only. Actions do not re-plan the day. |
| Learning from behavior, explainable suggestions | `ObservationEngine`, `SuggestionEngine`, evidence and confidence bands, `LearnedPreference` with rollback, `InsightsView` (V) | No observations about durations, interruptions or notification effectiveness |
| Quick capture | `CaptureInterpreter` (local), `QuickCaptureSheet` (V) | — |
| Lato, calm visual system | Lato and design tokens exist (V); `docs/design-system.md` specifies a **vermillion** accent (D) | The brief asks for a **light green** accent and a less dense UI. That conflicts with the documented design (D-05). |

### Likely causes of the unreliable notifications (hypotheses from verified code; Phase 1 must confirm them)

1. **Reminders follow a fixed timetable, not the plan.** `NotificationPlanner` schedules gym at the fixed `gymHour` and `gymMinute` on gym weekdays (`NotificationPlanner.swift:62-90`). Timeline `TimeBlock`s get no reminders. When the day changes, the reminders don't. (V)
2. **Reminders are refreshed only while the app runs.** That happens on launch, on foreground, after writes and after a notification action. There is no `BGAppRefreshTask` (V). If the app isn't opened, the pending set goes stale.
3. **Reminders are easy to dismiss.** They use the normal interruption level, with no time-sensitive level. Focus can silence them. (V: no `interruptionLevel` usage found; confirm in Phase 1)
4. **Acting on a reminder changes nothing.** Actions can't express "still working" or "start now". So acting on a reminder doesn't change the plan, and the next reminder is just as wrong. (V)
5. **Old reminders can still fire.** Weekly repeating triggers keep firing on days the user already trained or is away until a refresh happens. (U: verify)

## 3. Platform reality check

The brief is right to be skeptical here. Items marked **U** need a spike before anyone designs around them.

| Want | Feasibility | Evidence and notes |
|---|---|---|
| iPhone app runs continuously in background | **Not possible** | iOS doesn't allow it. Use pre-scheduled local notifications, reconcile on every opportunity, and treat `BGAppRefreshTask` as opportunistic only. |
| Read Teams notifications on the iPhone | **Not possible** | iOS apps can't read other apps' notifications. |
| Alarm-style alert for the morning briefing | **Feasible on iOS 26+ via AlarmKit** | `AlarmManager.schedule(id:configuration:)` and `requestAuthorization()`; one-time and weekly schedules; iOS 26.0+ ([AlarmKit docs](https://developer.apple.com/documentation/alarmkit.md), [scheduling sample](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit.md), [WWDC25-230](https://developer.apple.com/wwdc25/230)). Our deployment target is iOS 17 → D-02. Exact behavior under silent mode and Focus: **U**, verify on device. There are forum reports of late alarms on locked devices ([thread](https://developer.apple.com/forums/thread/825427)). |
| Alarm triggered **by a remote Teams event** while asleep | **U, likely unreliable** | The app has to run to schedule an AlarmKit alarm. Waking it with a background push is throttled and not guaranteed. Realistic options: (a) a time-sensitive push from the companion (breaks through Focus only if the user allows it; doesn't override the silent switch); (b) always ring at the briefing time, with the content filled in when available. Spike S-3. |
| "Sounds like a call" | **Not allowed** | Simulating a call with CallKit to get past system restrictions is a misuse, and App Review rejects it. Critical Alerts need an Apple entitlement meant for health, safety or security apps, so they're unlikely to be granted. |
| Teams messages and mentions via Microsoft Graph | **Feasible only if the tenant allows it, U** | Chat-message change notifications: delegated `Chat.Read` (work or school accounts only); application permissions need `Chat.Read.All` (admin consent) ([Graph docs](https://learn.microsoft.com/graph/teams-changenotifications-chatmessage)). Webhooks need a public HTTPS endpoint, which means infrastructure. Licensing and metering of `getAllMessages` is contradictory across Microsoft pages ([licensing](https://learn.microsoft.com/en-us/graph/teams-licenses)). Whether the work tenant allows user consent for a personal app: **U**, spike S-1. |
| Alternative: read Teams toasts on Windows | **Possible, U** | The official Windows API `UserNotificationListener` reads toasts with user permission. It isn't scraping, but it depends on how new Teams raises toasts and on corporate device policy. Spike S-1 compares it with Graph. |
| Windows companion → iPhone with no backend | **Feasible with caveats** | The companion can call APNs directly, using token auth with a `.p8` key ([APNs token auth](https://developer.apple.com/documentation/usernotifications/establishing-a-token-based-connection-to-apns.md)). This needs a **paid Apple Developer Program** membership (U for free provisioning → D-03). Pairing: the iPhone gives the companion its device token once. |
| 24/7 monitoring while the PC sleeps | **Not possible without a cloud component** | The companion only runs while the PC is awake. Real 24/7 coverage needs a cloud relay (for example an Azure Function webhook). That is a larger privacy and ops decision → D-01. |

## 4. Phased roadmap

Each phase can be released on its own, is tested, and has its own PLAN. **Order changed from the brief:** notification reliability moves up because it's the main pain. The Teams/Windows feasibility spike runs early because its answer shapes the architecture, but building it comes late.

### Phase 0: Safety net (no user-visible change)
Purpose: make the later phases safe for existing data.

- Run a build and test baseline, with DerivedData outside the repo.
- Untrack `.derivedData/` (TD-001).
- **Introduce `VersionedSchema` V1** that matches the current 27 models exactly, plus a `SchemaMigrationPlan` (TD-003 / C-03 → ADR).
- Add a migration test against a fixture store from the current build.
- Log save failures (TD-004).
- Add tests for `StreakMath` and `PeriodicTask` due logic (TD-007).
- Thread `AnchorClock` through the date paths that later phases touch (TD-005).
- **Exit:** tests are green, the schema is versioned, and there are no behavior changes.

### Phase 1: Reliable, plan-driven notifications
Purpose: fix the core pain.

- Gather evidence for the §2 hypotheses: device logs and the pending-request dump.
- **Notifications follow the actual plan.** Each reminder is created from that day's `TimeBlock`s and routines, not from fixed hours. Gym becomes a real time block.
- **Reconcile on every opportunity:** launch, foreground, every write, every notification action, and `BGAppRefreshTask` (opportunistic). Use a one-shot rolling horizon of about 48h instead of weekly repeats.
- **Interactive actions** by kind:
  - workout: Start, +15 min, Reschedule, Skip today
  - study: Start, Need 30 more min, Postpone
  - sleep: Wind down, Finish task, +15
  - work: Still working, Done
- Actions write status and completion events with no app launch.
- **Interruption levels:** time-sensitive for important items (entitlement), passive for low-priority ones.
- Keep quiet hours and the cap. Add de-duplication and cooldowns.
- **Exit:** scenario tests 7–10 from the brief (termination, restart, revoked permission, action without opening the app), plus device checks.

### Phase 2: Status, interruptions, and sleep-protected replanning
- One-tap **status**: working, meeting, studying, exercising, break, travelling, running late, unavailable, custom. Persisted as events, with actual start, end and pauses. This extends `CurrentActivityOverride` and `ActivityCompletionEvent`.
- **Sleep becomes a hard constraint:** target bedtime and wake time, minimum duration, wind-down buffer, and recovery after late work.
- Work can be fixed hours, flexible, or "extended".
- `PlannerEngine` extensions:
  - re-plan triggered by a status report, an extension, or partial completion (45 of 120 min)
  - report **what doesn't fit** and suggest postponing it, instead of pushing everything later
  - prefer stability (don't re-plan for trivial changes)
- How much is applied automatically: D-04.
- **Exit:** brief scenarios 1–6 and 14 as deterministic engine tests.

### Phase 3: Today redesign, navigation, and visual refresh
- **Today becomes Now / Next / Later.** Now shows the status control and quick actions: complete, pause, extend, reschedule.
- **Navigation:** Today · Plan · Goals · Progress · Settings. Workout, Nutrition and Skincare move under Plan, Goals or Progress (D-06).
- Apply the visual direction from D-05: fewer cards, more whitespace, a single accent.
- Add a UI test target.
- **Exit:** accessibility QA script passes; UI tests cover the main flows.

### Phase 4: Goals and interview preparation
- New models: `Goal`, `Milestone`, `Topic`, practice sessions, recurrence rules, revision and mock-interview sessions, all added through a schema migration (V2).
- The planner spreads goal work across available time. Missed sessions are recovered without guilt.
- Show progress.
- Workout moves to a goal-driven recurring activity, with existing data preserved.
- **Exit:** a migration test from V1 passes, and the planner distributes goal work in tests.

### Phase 5: Work awareness (Teams) and morning briefing
Depends on spikes S-1 to S-3 and on D-01 to D-03.

> **Split (2026-12-06, PLAN-007).** Phase 5a, the local morning briefing and the AlarmKit wake alarm, needs none of the Teams spikes and is implemented on `phase-5a-briefing`. Phase 5b (the Windows companion, Teams ingestion and urgent escalation) still waits for S-1, S-2, D-01 and D-03.

- Windows companion (stack TBD in the spike, likely a .NET worker plus tray):
  - Teams ingestion through the chosen mechanism
  - urgency classification by rules (DMs, @mentions, VIP contacts and chats, meeting changes)
  - local queue
  - token storage with DPAPI or Credential Manager
  - retention limits
- Companion-to-iPhone: APNs direct, with pairing. No backend, unless D-01 decides otherwise.
- iPhone side:
  - briefing screen
  - morning alarm via AlarmKit (iOS 26)
  - urgent escalation via time-sensitive push, with its limits stated in the UI
- Settings: briefing time, thresholds, VIP list, quiet hours, disconnect.
- **Exit:** brief scenarios 11–13 and the expired-token path are tested.

### Phase 6: Execution intelligence
- Extend `ObservationEngine` with:
  - actual vs estimated duration
  - interruption patterns ("workouts missed after work runs past 7 PM")
  - which reminders lead to action
- Suggestions stay **proposals with evidence**. That fits `docs/smart-scheduling.md` autonomy levels 1–2.
- Optional LLM only behind an interface and off by default (D-07).
- **Status (2026-12-07):** implemented by PLAN-008 (four local patterns, schema V5, no LLM); on branch `phase-6-execution-intelligence`, not merged.

### Spikes (research only, no app code; can start immediately)
- **S-1 Teams access:**
  - Test delegated `Chat.Read` consent on the work tenant via Graph Explorer.
  - Measure what delta polling of `/me/chats` returns.
  - Compare with `UserNotificationListener` on the work PC.
  - Check corporate policy on running a personal app on the work device.
- **S-2 Push without a backend:** send an APNs push from a desktop script to a dev build, using token auth.
- **S-3 Alarm behavior:** on a device running iOS 26, test an AlarmKit alarm under silent mode and Focus. Check whether a push can schedule an alarm while the app is suspended.

## 5. Decisions required (user)

Each decision gets a Proposed ADR when its phase or spike starts. Recommendations are **P**.

| ID | Decision | Recommendation | Blocks |
|---|---|---|---|
| D-01 | **Exception to local-only.** Allow network use for Teams ingestion and cross-device delivery? | Allow a narrow exception. Only the Windows companion talks to Microsoft Graph and APNs. The iPhone app gets pushes but makes no network calls of its own. No Anchor backend, no accounts, no analytics. Revisit a cloud relay only if the coverage gap while the PC sleeps turns out to matter. | Phase 5, S-1, S-2 |
| D-02 | **Decided 2026-12-06: raise to iOS 26** (amendment 1). **Raise the deployment target to iOS 26?** (AlarmKit; the app already uses iOS 26 APIs behind `#available`) | Yes, raise it. It's a personal app and the dev device runs iOS 26. Alternative: keep 17 and gate AlarmKit features. | Phase 5 (and simplifies Phase 3) |
| D-03 | **Paid Apple Developer Program** (needed for APNs and the time-sensitive entitlement) | Required for Phase 1 time-sensitive alerts and for Phase 5. | Phase 1 partially, Phase 5 |
| D-04 | **How much re-planning is automatic?** The brief says "automatic rescheduling"; product contract 2 says proposals need accept/edit/dismiss. | Keep confirmation (level 2). Add explicit opt-in rules for low-risk moves only (level 3), such as "move flexible study after work runs late, never touch sleep". | Phase 2 |
| D-05 | **Decided 2026-12-06: light green** (amendment 1). **Visual direction:** light green accent (brief) vs vermillion (`docs/design-system.md`) | The user's call. Whichever is chosen, update `design-system.md` first, then the tokens. | Phase 3 |
| D-06 | **Decided 2026-12-06: Today · Plan · Progress · Settings** (amendment 1). **Navigation:** where Workout, Nutrition and Skincare live | Today · Plan · Goals · Progress · Settings. Workout goes under Goals or Plan. Nutrition and Skincare go under Progress or Plan, as routines. | Phase 3 |
| D-07 | **LLM use** (on-device vs cloud vs none) | None until Phase 6. If added, it's off by default, recommends only, and on-device is preferred. Any cloud use falls under D-01. | Phase 6 |

## 6. Cross-cutting rules for every phase

- Persistence changes go through the versioned schema with a migration test. No store resets (`.claude/rules/swiftdata.md`).
- The scheduling logic stays in pure `Domain/` engines with an injected clock. Each brief scenario becomes a deterministic test.
- No feature counts as done just because its UI exists. A feature isn't done until its tests and device checks pass.
- Undo, history, and the "no guilt" copy from `docs/product-context.md` contracts 1–3 still apply.
- Platform limits are stated in the UI (for example, "Urgent alerts need Time Sensitive notifications enabled").

## 7. Risks

| Risk | Mitigation |
|---|---|
| The work tenant blocks consent, so Graph isn't usable | Spike S-1 first; `UserNotificationListener` as the fallback; otherwise run the briefing on calendar data only |
| Corporate policy forbids a personal companion on the work PC | Check in S-1 before building anything |
| Schema changes break existing data | Phase 0 adds the versioned schema and migration tests before any model change |
| The re-planner churns the day and erodes trust | Stability scoring, confirmation by default (D-04), explainable diffs |
| Too much scope for one person | Phases are independently useful; Phases 0–2 alone address the main pain |

## 8. Validation of this plan

This plan doesn't change code. The spike outcomes and each phase plan's impact analysis will check the assumptions here. The U items in §3 must be resolved before Phase 5 is planned in detail.

## Amendment 1 (2026-12-06): UI foundation moves ahead of status and sleep

**Why:** every later phase adds screens: the status control, sleep settings, "what doesn't fit" proposals, goals, and the briefing. Building them on the current look means redoing them after the redesign.

**New order.** Phases 0 and 1 are done. In the list below, the old phase numbers are in brackets.

| New | Phase | Notes |
|---|---|---|
| 2 | **UI foundation** (part of old 3): design system in light green, component kit, navigation Today · Plan · Progress · Settings, Today restructured as Now / Next / Later using today's actions, remaining screens restyled, UI test target, iOS 26 target | Planned in PLAN-004 |
| 3 | Status, interruptions and sleep-protected replanning [old 2], **plus** the Now status control and quick actions (pause, extend) [the rest of old 3], built with the Phase 2 components | PLAN-003 calls this "Phase 2" |
| 4 | Goals and interview preparation [unchanged]. Adds the **Goals** tab, so navigation becomes Today · Plan · Goals · Progress · Settings | |
| 5 | Work awareness (Teams) and morning briefing [unchanged] | |
| 6 | Execution intelligence [unchanged] | |

**Split rationale:** the Now area's status control needs the status model from the status phase. Building the control now would mean either pulling status work forward or adding a control that does nothing, and the repo rules forbid placeholders. So the UI foundation lays out Now / Next / Later with the actions that exist today (complete, edit or reschedule, correct the current activity), and Phase 3 adds status to that layout.

**Decisions taken** (from §5):
- **D-02:** raise the deployment target to **iOS 26**. The app will no longer install on iOS 17–25.
- **D-05:** **light green** is the single accent. `docs/design-system.md` is updated first, then the tokens. The exact values need your approval from a component gallery (PLAN-004).
- **D-06:** tabs are **Today · Plan · Progress · Settings**.
  - Workout, Nutrition and Skincare become routines under Plan.
  - Their history goes under Progress.
  - Settings becomes a tab.
  - Goals is added in Phase 4.

## Outcome

_(filled when the roadmap is complete or superseded)_
