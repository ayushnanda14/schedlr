# Roadmap 2: Anchor as assistant-and-mom

## Context

You want Anchor to behave like a personal assistant and a mom who is always around: it asks, follows up, and doesn't let things slide. Much of the base is already built and merged on `main` (PLAN-002…010): plan-driven reminders with actions, sleep window and "Going to bed", status and replanning, goals with interview-prep topics, morning briefing with an AlarmKit wake alarm, and execution-intelligence suggestions.

This roadmap covers only the gaps between that and what you described. It is direction, not approval to build: each phase becomes its own `engineering/plans/PLAN-NNN` with its own approval, per CLAUDE.md.

Your choices (2026-12-10): location **fully automatic** ("Always" permission); quiz source **built-in bank + your own cards**, no network; gamification **in between, closer to calm**.

## What exists vs what's missing

| You asked for | Already there | Gap |
|---|---|---|
| Notifications you answer, not banners that vanish | Action buttons on every reminder kind; ledger of outcomes | Follow-up until answered; typed answers; iOS itself controls banner persistence |
| "When did you sleep?" if not logged | "Going to bed" in app, bedtime cue | Morning question when last night has no log |
| "Did you wake up?" and re-alarm | AlarmKit wake alarm + briefing | Wake check and a backup alarm after N minutes |
| Mode from location | Manual mode (normal / living alone / away) | No location code at all |
| Interview prep that teaches | Goals, topics, weekly sessions, revision of old topics | No questions, quizzes, or spaced repetition |
| Home exercise | Gym split, sets, progression | No no-equipment program |
| Timetable that bends; football nights | Planner, sleep-protected replanning, late-night flag | No "late event tonight" that shifts tonight and tomorrow |
| Gamified progress | Streaks, weekly goal counts | Rings, forgiving streaks, topic mastery |

## Phases (in recommended order)

### A. Sleep and wake follow-ups (PLAN-012) — no new permission
- **Morning sleep question.** If last night has no bedtime logged, the briefing notification is preceded by "When did you get to sleep?" with buttons *On time*, *About an hour late*, and *Enter time* (a text-input action). Answer writes the same record "Going to bed" writes.
- **Wake check.** N minutes after the wake alarm (default 10, setting in Sleep settings): "Are you up?" with *I'm up* and *10 more minutes*. A backup AlarmKit alarm is scheduled for N+5 at the same time as the main one and is cancelled by *I'm up*, so it works with the app closed.
- **Follow-up rule, reusable.** A reminder marked "needs an answer" is re-posted once after a set gap if it wasn't acted on, then stops. Cap of one follow-up so it nags like a mom, not like spam.
- Reuse: `BriefingAlarmScheduler`, `AlarmClient`, `NotificationPlanner`, `NotificationActionRouter`, `NotificationLedger`. Schema V6 for the new settings (ADR-001 rules).
- **Platform limit to know:** an app can't force a banner to stay. You set *Settings → Notifications → Anchor → Banner Style → Persistent* yourself once. Time-sensitive delivery still depends on the paid-account question (D-03, PLAN-011).

### B. Automatic mode from location (PLAN-013) — new permission, needs an ADR
- Two city-sized regions (Hyderabad home, Bangalore home, ~25 km) monitored with CoreLocation region monitoring; anything else for a full day means *away*. Entering a region switches mode, posts a quiet "Switched to Bangalore mode — Undo", and replans reminders.
- A once-a-morning check at the first background refresh or briefing covers missed region events.
- Coordinates are stored on device only; nothing is sent anywhere. Needs "Always" permission and its Info.plist strings via `project.yml`.
- Reuse: `UserProfile.currentMode`, `BackgroundRefresh`, `UndoCoordinator`. Map your three places onto the existing `AppMode` cases rather than adding new ones.

### C. Late nights and the bending timetable (PLAN-014)
- Quick capture understands "match tonight 12:30–2:30". It becomes a late event; tonight's sleep window moves, tomorrow's wake alarm, briefing and morning blocks shift, keeping your minimum sleep.
- Applied automatically with one Undo, since you asked for automatic. This relaxes decision D-04 (proposals need accept) for this one case, so it needs your explicit yes in the plan.
- Fixtures are entered by you (one line each, or repeat weekly). No fixture feed, so no network.
- Reuse: `CaptureInterpreter`, `SleepWindow`, `PlannerEngine`, `DayException`, the existing late-night flag.

### D. Interview prep that follows learning science (PLAN-015)
Design, from what is well established about learning:
- **Retrieval practice:** a 5–10 minute quiz before any reading; recalling beats re-reading.
- **Spaced repetition:** each card comes back at growing gaps (1, 3, 7, 16, 35 days), reset to 1 on a miss. Simple Leitner boxes, not a tuned algorithm.
- **Interleaving:** quizzes mix topics; focus blocks take one new pattern and two problems.
- **Weekly shape:** five short weekday sessions (quiz + one focus block), one mock on the weekend, one weekly review of weak topics. Short and daily beats long and rare.
- **Sleep:** light review in the evening, nothing heavy inside wind-down.

Build:
- A bundled question bank I write (DSA patterns, complexity, core CS, system-design basics), tagged to the existing interview topics, plus your own cards. A card can link out to a LeetCode problem or course page.
- Self-graded answers (*Got it / Shaky / Missed*) drive the schedule and a per-topic mastery level.
- "Quiz due" joins the existing goal reminders; one question can be answered straight from the notification.
- Reuse: `Goal`/topic models, `GoalPlanner`, `GoalCoordinator`. New card and review models → schema V7.

### E. Training at home (PLAN-016)
- A "Where I train" setting (gym / home, no equipment). Home gets a seeded bodyweight split with the same logging, sets and progression (reps and harder variations instead of weight).
- Can follow location mode later; not in the first cut.
- Reuse: `Exercise`, `GymScheduleDay`, `WorkoutProgression`, `SeedData`.

### F. Progress worth coming back to (PLAN-017)
- Weekly ring per goal on Today; streaks that forgive one missed day; topic mastery levels from phase D; a small moment (haptic + line of copy) at milestones; a weekly recap in Sunday's briefing.
- No points, no XP, no loss framing. Stays inside the calm principle.
- Reuse: `StreakMath`, Progress views, `Haptics`, `MorningBriefing`, kit components from PLAN-004.

### G. Experience pass (PLAN-018) — recommended right after A
Verified today: the design system, component kit and Today · Plan · Goals · Progress · Settings navigation exist (PLAN-004). There is no animation or haptic feedback API in use beyond `Haptics`, and no widget, Live Activity or App Intent. `TodayView.swift` is 1,213 lines.

- **G1. Anchor outside the app** (the biggest "always around" win):
  - A **Live Activity** for the current block or status on the lock screen and Dynamic Island, with *Done* and *+15* buttons.
  - **Widgets**: Now/Next on the home screen, goal rings on the lock screen.
  - **App Intents** for the Action button, Siri and Shortcuts: *Going to bed*, *I'm up*, *Start workout*, *Log status*.
  - Needs a widget extension target and an app group so it can read the store. That is a new target and capability, so it needs your approval in the plan; whether a free account allows the app group on your phone is not yet checked.
- **G2. One-tap Today.** One primary card (Now) with one obvious action; everything else answerable in one tap or a swipe; fewer sheets. Split `TodayView` into its sections while doing it, with no behavior change beyond the agreed screens.
- **G3. Motion and feedback.** A completion animation, numbers and rings that animate when they change, symbol effects, haptics on every commit. All of it off under Reduce Motion.
- **G4. One voice.** A short copy guide so every notification and screen sounds like the same warm, direct person; applied to existing strings.
- Reuse: kit components and tokens (`AnchorColor`, `AnchorFont`, `AnchorSpacing`), `Haptics`, `NowActions`, `DeepLinkInbox`, the `AnchorUITests` target.

### UX bar for every phase (A–F as well)
- **Gallery first.** Each plan shows its screens as a gallery (as PLAN-004/005/006 did) for your OK before the UI is built.
- **Core action in one tap**, from the notification or the lock screen where iOS allows.
- **Checked at** the largest text size, dark mode and VoiceOver, plus a UI test for each new flow.
- **A day-of-use review by you** closes each phase; what annoys you becomes the next change.

## Decisions each plan will ask you for
- **G:** a widget extension target and an app group (new capability).
- **B:** an ADR for location use (permission level, what is stored). You already chose "Always".
- **C:** automatic apply with Undo as an exception to D-04.
- **A, D:** schema V6 and V7 under ADR-001 (frozen previous version, fixture, migration tests).
- **Carried over:** D-03 paid account (time-sensitive delivery); PLAN-011 spike still running.

## Verification (per phase)
- Unit tests with `FixedAnchorClock` and `FakeNotificationCenter` for every new rule (follow-up cap, wake-check cancel, region → mode, late-event shift, card intervals).
- Migration tests from every fixture when the schema changes.
- One full suite and one reviewer pass per milestone (lean mode); `xcodebuild test … -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'`.
- Device checks by you, since the simulator can't prove them: lock-screen text input, backup alarm with the app closed, region entry on a real trip, a real match night.

## Next step on approval
Write `PLAN-012` (phase A) from the template, with impact analysis, and stop for your approval. Implementation then runs with `superpowers:subagent-driven-development`, commits only, no PRs.
