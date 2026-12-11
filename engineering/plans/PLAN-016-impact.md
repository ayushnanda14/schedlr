# PLAN-016 impact analysis: training place (Home / Gym) and walks

- **Written:** 2026-12-11, PLAN-016 task 1, from source at `a046e15` (grep of `Anchor/`, `Shared/`; frozen `AnchorSchemaV*` copies excluded).
- **Scope:** every reader and writer of `Exercise`, `GymScheduleDay`, `WorkoutSession`, `NotificationPreferences.gymEnabled` / `gymHour` / `gymMinute`, and user-visible "gym"/"Gym" strings. Analysis only: this document changed no code.
- **Labels:** **V** = Verified by reading the line at `a046e15`. **U** = Unknown (behaviour not traced end to end, or depends on a decision not yet made).
- **"Under Home"** is what a later PLAN-016 step must decide or change when `UserProfile.trainingPlace == .home`. "None" means the line is place-neutral.

## Key findings

1. **The program filter is the one central change.** Every exercise list (`WorkoutView.todayExercises`, `TodayView.exercises` → `CompactGymLogger`) filters only by `splitDay`. With home exercises in the same table, both lists must also filter by `place == trainingPlace`, or gym and home exercises mix. (V)
2. **`GymScheduleDay` stays the single schedule for both places** (plan: "same split days"). Its readers (planner, briefing, goals, shortcuts) need no change for scheduling; only wording. (V)
3. **`WorkoutSession` has no place.** Sessions, sets, streaks, "trained days", the fitness goal count and suggestions all count sessions regardless of place, which is what the plan wants ("history and the fitness goal's weekly count work as for the gym"). History cannot tell a home session from a gym one; acceptable for now, noted as a follow-up. (V)
4. **Gym reminder settings are reused for home.** `gymEnabled` / `gymHour` / `gymMinute` drive the reminder; under Home only the wording changes ("Home workout"). The notification kind `anchor.gym` and thread `"gym"` are identifiers, not user text, and can stay. (V; the plan leaves "new kind vs variant" open → U)
5. **Weight-based progression** (`WorkoutProgression.isReadyToIncreaseWeight`, deload nudge) is meaningless at home; the variation hint replaces it. (V that it is weight-based; U how the step-3 hint attaches.)
6. **Widgets, App Intents and the widget snapshot contain no "gym" text and no reads of these models** beyond `ShortcutActions.startWorkout` (via `GymScheduleDay` + `ensureWorkoutSession`). (V)

## Table

| File:line | What it does | Under Home | Label |
|---|---|---|---|
| `Anchor/Models/Exercise.swift:5` | `Exercise` model (name, split, sets, reps, order) | V7 adds `placeRaw` (default `gym`) and `place` | V |
| `Anchor/Models/GymScheduleDay.swift:5` | weekday → split day | None (shared by both places) | V |
| `Anchor/Models/WorkoutSession.swift:5` | a day's session, cascades `SetLog` | None; sessions carry no place | V |
| `Anchor/Models/SetLog.swift:10` | inverse `session: WorkoutSession?` | None | V |
| `Anchor/Models/NotificationPreferences.swift:6,17,18` | `gymEnabled`, `gymHour`, `gymMinute`; `anyEnabled` (`:104`), `snapshot` (`:120,129,130`) | Reused for the home reminder; V7 adds walk fields; `anyEnabled` should include `walkEnabled` when walks ship | V |
| `Anchor/Models/Enums.swift:113` | `HistoryFilter.gym` "Gym" chip | Wording ("Workout"?) — decide in step 2 gallery | U |
| `Anchor/Domain/NotificationPlanning.swift:75` | `NotificationKind.gym = "anchor.gym"` | Identifier only; keep or add home variant (plan leaves open) | U |
| `Anchor/Domain/NotificationPlanning.swift:122,131,132,155,164,165` | snapshot gym fields + defaults | None; V7 mirrors walk fields | V |
| `Anchor/Domain/NotificationPlanner.swift:72` | plans gym reminders when `gymEnabled` and not away | Same gating; home wording | V |
| `Anchor/Domain/NotificationPlanner.swift:187-245` | gym reminder: block time or `gymHour`, title "`<split>` today", reason text, thread `"gym"` | Title/body need "Home workout" wording; split title from `SplitDay.displayName` is place-neutral | V |
| `Anchor/Domain/NotificationPlanner.swift:668` | snapshot `anyEnabled` | Add walk later | V |
| `Anchor/Domain/MorningBriefing.swift:249-257` | briefing item "Gym day: `<split>`", reason "Today is a gym day in your split.", short "Gym: …" | Home wording; needs the place passed in (not in briefing input today) | V |
| `Anchor/Domain/SuggestionEngine.swift:38` | morning-gym suggestion action uses `gymHour/gymMinute` | Wording only | V |
| `Anchor/Domain/SuggestionDomain.swift:29,63,299,303,359,378,397,400` | "Morning gym", "gym reminders", "Try a morning gym reminder?", "… gym days …" copy | Wording; logic unaffected | V |
| `Anchor/Domain/SuggestionDomain.swift:251-277` | suggestion context and rollback carry `gymHour/gymMinute` | None | V |
| `Anchor/Domain/CaptureInterpreter.swift:108,234` | "gym"/"workout" words classify captures as exercise / commitment | None (input parsing; could add "home workout", optional) | V |
| `Anchor/Services/SeedData.swift:7,160` | seeds 25 gym exercises once if none exist | Step 3 adds a home seed, once, only if no home exercises (existing exercises stay `gym` via V7 default) | V |
| `Anchor/Services/SeedData.swift:65,66,71` | `uniquifyIDs` over exercises, sessions, schedule | None | V |
| `Anchor/Services/SeedData.swift:170-183` | seeds the weekly `GymScheduleDay` split | None | V |
| `Anchor/Services/SeedData.swift:209-210` | checklist items "Pre-workout snack", "Gym session" (category `.gym`) | Existing rows keep their title; wording of new seeds is a step-2 question | U |
| `Anchor/Services/LocalSwiftDataStore.swift:187-198` | `ensureWorkoutSession` (one per day per split) | None | V |
| `Anchor/Services/LocalSwiftDataStore.swift:200-235` | `logSet`, notes, deload | Weight 0 for home sets (already supported by rep-only exercises) | V |
| `Anchor/Services/LocalSwiftDataStore.swift:269` | history rows from sessions (top set by weight) | Home sessions show reps; "top" by weight is 0 → copy may read oddly | U |
| `Anchor/Services/LocalSwiftDataStore.swift:433` | insights over set logs | None functionally | V |
| `Anchor/Services/LocalSwiftDataStore.swift:489` | `workoutSession(id:)` | None | V |
| `Anchor/Services/WorkoutProgression.swift:8-81` | today's session, weight increase, deload nudge | Weight increase / deload off for home exercises; variation hint instead | V |
| `Anchor/Services/NotificationScheduler.swift:139,265` | fetches `GymScheduleDay` for planning | None | V |
| `Anchor/Services/NotificationScheduler.swift:539` | `gymSuppressedDays`: days with a logged set or a skipped gym reminder | None (home sessions count) | V |
| `Anchor/Services/BriefingRepository.swift:96-99` | gym days + settled days into the briefing | Must also pass the training place for wording | V |
| `Anchor/Services/BriefingUpgrade.swift:27` | reads `gymEnabled` for one-time upgrade | None | V |
| `Anchor/Services/ExecutionFactsRepository.swift:38-42,207` | workout days from sessions; gym reminder kind when `gymEnabled` | None | V |
| `Anchor/Services/GoalRepository.swift:308-364` | fitness goal seeded from gym weekdays and `gymHour` ("fitness.fromGym") | None (same schedule) | V |
| `Anchor/Services/GoalRepository.swift:436` | trained days from sessions for goal progress | None | V |
| `Anchor/Services/SuggestionCoordinator.swift:60-66,297,405,487,498` | gym hour edits, rollback, enabling gym reminders | None | V |
| `Anchor/Services/SuggestionCoordinator.swift:218-232` | gym completion dates from sessions, "gym session" checklist, events titled "gym" | Home sessions count; title matching on "gym" misses "Home workout" blocks | U |
| `Anchor/Intents/ShortcutActions.swift:59-67` | "Start workout": today's split, ensure session | None (place-neutral); intent title "Start workout" is neutral | V |
| `Anchor/Utilities/GymDay.swift:4` | split for a date from the schedule | None | V |
| `Anchor/Utilities/PreviewContainer.swift:16` | preview session | None | V |
| `Anchor/Views/Workout/WorkoutView.swift:10-33` | queries exercises/sessions/schedule; `todayExercises` filters by split only | **Must filter by place** | V |
| `Anchor/Views/Workout/WorkoutView.swift:154` | "Gym reminders are paused while you're away." | Wording | V |
| `Anchor/Views/Workout/ExerciseLogCard.swift:5-8` | logs sets for an exercise | Variation hint for home; weight field for rep-only | U |
| `Anchor/Views/Workout/ExerciseHistoryView.swift:5-13` | history by exercise name | None | V |
| `Anchor/Views/Today/TodayView.swift:21-30` | queries schedule, all exercises, sessions | **Exercises must be filtered by place** before `CompactGymLogger` | V |
| `Anchor/Views/Today/TodayView.swift:178-183` | suggestion edit sheet with `gymHour` | None | V |
| `Anchor/Views/Today/TodayView+Workout.swift:13-18` | `CompactGymLogger`, `ensureWorkoutSession` | Receives place-filtered exercises | V |
| `Anchor/Views/Components/CompactGymLogger.swift:7-101` | next set target and logging | Type name only; works for rep-only | V |
| `Anchor/Views/Components/SuggestionEditSheet.swift:56` | "Gym reminder" section | Wording | V |
| `Anchor/Views/Plan/PlanHomeView.swift:7` | queries `GymScheduleDay` | None ("Home" here is the Plan home screen, unrelated) | V |
| `Anchor/Views/SettingsView.swift:13-15,131,206,215` | "Gym schedule" section, gym schedule list, `gymEnabled` | Add "Where I train" row; section title wording | V |
| `Anchor/Views/NotificationSettingsView.swift:32,199,223-240` | "Gym day" toggle, "Gym time", copy mentioning gym | Wording; walk settings land here later | V |
| `Anchor/Views/InsightsView.swift:122` | "Morning gym" toggle | Wording | V |
| `Anchor/Views/OnboardingView.swift:55` | "A calm daily system for gym, …" | Optional wording | V |
| `Anchor/Views/Goals/GoalDetailView.swift:108`, `GoalsHomeView.swift:100`, `GoalEditorView.swift:55,81` | "gym day(s)", "Settings › Gym schedule" | Wording (must match any Settings title change) | V |
| `Anchor/Views/HistoryView.swift:11,281,423` | filter chips incl. "Gym"; session rows | Chip wording | V |
| `Anchor/Views/Debug/ComponentGallery.swift:201,227,416` | sample "Gym" strings | Debug only | V |
| `Shared/WidgetSnapshot.swift`, `Shared/WidgetViews/*` | no gym reads; "Gym until 19:00" is a doc comment example | None (block titles pass through) | V |

## Not in scope of this analysis

- Walk feature readers (none exist yet). `WalkDay` and walk prefs are new in V7 with no readers.
- CoreMotion / step count: no existing code (U for permission copy; plan option B).
