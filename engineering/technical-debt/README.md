# Technical Debt Register

Record debt that has actually been observed, not speculative criticism.

Each item should include:
- ID and concise title.
- Status: Open / Accepted / In progress / Resolved.
- Evidence: source paths, symbols, tests, or reproducible behavior.
- Impact and likelihood.
- Why it matters to users or future changes.
- Suggested remediation and estimated scope.
- Related modules and ADRs.

Fix data-loss risks, privacy violations, correctness bugs in date and streak logic, and fragile persistence before cosmetic refactors.

## Items

The items below were observed during baseline initialization on 2026-12-06, at commit `8da4ee3`. Every remediation listed is **Proposed** and needs its own plan or approval.

| ID | Title | Status | Severity |
|---|---|---|---|
| TD-001 | Build artifacts and ignored docs tracked in git | Resolved | Medium |
| TD-002 | README describes Phase 1; code is past Phase 2.2 | Resolved | Low |
| TD-003 | No SwiftData migration plan; container failure is `fatalError` | Resolved | High |
| TD-004 | Save errors swallowed (`try? context.save()`) | Partially resolved | Medium |
| TD-005 | Date logic bypasses the injectable `AnchorClock` | Resolved (entry points keep defaults) | Medium |
| TD-006 | Dead legacy streak logic in `DailyChecklistItem` | Resolved | Low |
| TD-007 | Test gaps in date- and streak-sensitive code | Resolved | Medium |
| TD-008 | Legacy `DayScopedFlag` UserDefaults keys never cleaned up | Resolved (scan runs once; keys kept) | Low |
| TD-009 | Unused `PlaceholderTabView` | Resolved | Low |
| TD-010 | `uniquifyAllRecordIDs` skips the 6 schedule models | Open | Low (U) |
| TD-011 | AGENTS.md has guidance written for the web | Open | Low |
| TD-012 | Two CaptureInterpreter tests depend on the real current date | Resolved | Low |
| TD-013 | `NotificationPreferences.maxPendingRequests` is stored but unused | Open | Low |
| TD-014 | Block reminders have no on/off setting of their own | Resolved | Low |
| TD-015 | Notification day attribution near midnight; repeat snooze deliveries not recorded | Open | Low |
| TD-016 | `NotificationPreferences` bedtime fields stored but unused since the sleep schedule | Open | Low |
| TD-017 | Undo notice and onboarding title squeeze or truncate at the largest text sizes | Resolved | Low |
| TD-018 | A forgotten open status keeps pushing tonight's bedtime later | Resolved | Low |
| TD-019 | Reading a model's `isDeleted` in Swift code doesn't reflect the stored soft-delete flag | Resolved for soft-deleted types | Medium |
| TD-020 | The notification ledger is never pruned | Open | Low |
| TD-021 | Follow-ups are pre-scheduled for every gym and block reminder in the next 24 hours | Open | Medium |
| TD-022 | Backup alarms from earlier days can take AlarmKit slots; the per-app limit is unknown | Open | Medium (U) |
| TD-023 | Follow-ups are not moved out of quiet hours | Open | Low |
| TD-024 | The iPhone 17 simulator's own store fails to open ("unknown model version"), and it renders everything dark | Open | Low |
| TD-025 | The settings UI test relies on coordinate taps | Open | Low |
| TD-026 | Small gaps in the sleep question and wake check | Open | Low |

### TD-001: Build artifacts and ignored docs tracked in git
- **Resolution:** PLAN-002 step 2 (`d359caf`). `.derivedData/` untracked; `AGENTS.md` and `docs/` kept tracked.
- **Evidence:** `git ls-files` shows 4,351 files under `.derivedData/`, plus `AGENTS.md` and `docs/*.md`. All of these are tracked even though `.gitignore` lists them. The ignore rules were added in `8da4ee3`, after the files had already been committed.
- **Impact:** a build into `.derivedData/` dirties the working tree. Commits get noisy, and the repo grows. It is also unclear whether `AGENTS.md` and `docs/` are meant to be versioned.
- **Remediation (P):** run `git rm -r --cached .derivedData`. Decide separately whether `AGENTS.md` and `docs/` should stay tracked (which means taking them out of `.gitignore`) or be untracked.

### TD-002: README describes Phase 1; code is past Phase 2.2
- **Resolution:** PLAN-009 M1. README rewritten to the current app (tabs, build, tests, data safety, layout) and pointing at `engineering/`.
- **Evidence:** `README.md` says "Phase 1 (current)", lists placeholder tabs, and describes an old folder layout. `ContentView.swift` shows five real tabs, and folders such as `Domain/` and `Theme/` exist.
- **Remediation (P):** update the README. Point to `engineering/architecture/SYSTEM.md` for structure.

### TD-003: No SwiftData migration plan; container failure is `fatalError`
- **Resolution:** PLAN-002 steps 3–5 (ADR-001): versioned schema V1 plus migration plan, a v0 fixture with migration tests, and `StoreUnavailableView` replacing `fatalError`.
- **Evidence:** there is no `VersionedSchema` or `SchemaMigrationPlan` anywhere. `AnchorApp.swift:17` calls `fatalError`. The comment at `SeedData.swift:35` points to an earlier migration that wasn't planned.
- **Impact:** if a schema change can't be inferred automatically, the app crashes on launch for existing users, with no way to recover. This is the highest data-integrity risk.
- **Remediation (P):** introduce `VersionedSchema` V1, matching the current schema exactly, before the next model change. Consider a recovery screen that is not destructive. Needs an ADR (candidate C-03).

### TD-004: Save errors swallowed
- **Partial resolution:** PLAN-002 step 5. All saves now log through `saveLogged`. The user still gets no feedback when a save fails.
- **Evidence:** `LocalSwiftDataStore.save()` uses `try? context.save()`. So do `ScheduleRepository.saveScheduleChanges()` and the seed call in `RootView`.
- **Impact:** a failed write looks like a success, so data the user entered can be silently lost.
- **Remediation (P):** at minimum, log failures with `os.Logger` (this stays on the device). Decide where to show errors to the user.

### TD-005: Date logic bypasses the injectable `AnchorClock`
- **Resolution:** PLAN-009 M2. `GymDay.split`, `DailyChecklistItem.isCompletedToday`, `UserProfile` late-night reset and activation, and `WorkoutProgression` (`lastSets`, `todaySession`, `shouldNudgeDeload`) take `now`/`calendar` with defaults; `LocalSwiftDataStore` weight, skincare and workout writes use the store's clock. Remaining `Date()` / `.current` defaults are at entry points (views, `NotificationScheduler.refreshSoon`, the notification bridge), where the real clock is intended. `PeriodicTask`'s convenience properties stay for views; the injectable forms exist.
- **Progress:** PLAN-002 step 6 added clock-injectable forms for `PeriodicTask`. PLAN-003 step 1 made `NotificationScheduler.refresh` pass `now:`/`calendar:` all the way through (task due state included). The other sites listed below remain.
- **Evidence:** these call `Date()` or `Calendar.current` directly:
  - `PeriodicTask.nextDueDate`, `isOverdue`, `isDueTodayOrOverdue`, `daysOverdue`
  - `DailyChecklistItem.isCompletedToday`
  - `GymDay.split`
  - `WorkoutProgression`
  - `LocalSwiftDataStore` weight, skincare and workout writes
  - `SmartTodayList`
  - the `NotificationScheduler` default `now` at call sites (`refreshSoon`, the bridge's `Date()`); everything below the entry point is injectable
  - the `StreakMath` default calendar
- **Impact:** behavior at the day boundary can't be tested deterministically. Different paths can disagree about what "today" is.
- **Remediation (P):** thread `clock` or `calendar` through, one area at a time. Add tests alongside each change.

### TD-006: Dead legacy streak logic in `DailyChecklistItem`
- **Resolution:** PLAN-002 step 7. The methods were removed. The persisted `streakIncrementedOn` property is kept and documented.
- **Evidence:** `toggleCompletion`, `completeToday`, `undoTodayCompletion` and `streakIncrementedOn` have no callers outside the model. They encode different streak rules after a gap than `StreakMath` does.
- **Impact:** someone could easily call this by mistake. Note that `streakIncrementedOn` is a persisted property, so removing it is a schema change.
- **Remediation (P):** remove the methods. Keep the property until a planned migration.

### TD-007: Test gaps in date- and streak-sensitive code
- **Resolution:** PLAN-009 M2. `DayLogicTests` covers `GymDay`, the checklist's today, the late-night reset, `WorkoutProgression`, the store's day-boundary writes, `NutritionMath` and `SkincareRotation`, in a non-UTC time zone. `TodayComposer` is already exercised by `RoutineHistoryTests` and `GoalRepositoryTests`; a UI test target exists since PLAN-004.
- **Progress:** PLAN-002 step 6 added tests for `StreakMath`, `PeriodicTask` and `SeedData`. Still missing: `TodayComposer`, `WorkoutProgression`, `NutritionMath`, `SkincareRotation`, `GymDay`, the late-night reset, and UI tests.
- **Evidence:** there are no tests for `StreakMath`, `TodayComposer`, `WorkoutProgression`, `NutritionMath`, `SkincareRotation`, `SeedData` backfills, `PeriodicTask` due logic, `GymDay`, or the late-night reset. There is no UI test target.
- **Remediation (P):** start with `StreakMath` and `PeriodicTask`. Both are pure, so they're cheap to test.

### TD-008: Legacy `DayScopedFlag` UserDefaults keys never cleaned up
- **Resolution:** PLAN-009 M1. After the first scan, `anchor.routineBackfill.v1.done` is set and later launches skip the scan. The legacy keys are left in place (removing them deletes stored data; not needed). Test: `testUserDefaultsBackfillRunsOnceAndKeepsLegacyKeys`.
- **Evidence:** `Utilities/DayScopedFlag.swift`. The only reader is `RoutineRepository.backfillRoutineCompletions`, and nothing removes the keys.
- **Impact:** small. Keys keep accumulating, and the backfill runs on every launch.
- **Remediation (P):** after the backfill has run, remove the keys or mark the migration as complete.

### TD-009: Unused `PlaceholderTabView`
- **Resolution:** PLAN-002 step 7. Deleted.
- **Evidence:** the only reference is its own `#Preview`.
- **Remediation (P):** delete it.

### TD-010: `uniquifyAllRecordIDs` skips the 6 schedule models
- **Evidence:** `SeedData.swift:36-58` covers 21 models but not Activity, PlanTask, TimeBlock, ScheduleConstraint, ScheduleChangeEvent or DayException.
- **Impact:** unknown. It matters only if those models went through a migration that produced duplicate IDs. They may have been added after that migration.
- **Remediation (P):** confirm when these models were introduced (check git history) before doing anything.

### TD-011: AGENTS.md has guidance written for the web
- **Evidence:** `AGENTS.md` mentions desktop vs. mobile layouts, keyboard focus states and "hooks". The app targets iPhone only. It also leaves `docs/ios-guidelines.md` and `docs/accessibility-qa.md` out of its source list.
- **Remediation (P):** align it with `CLAUDE.md`, or retire it in favor of `CLAUDE.md`.

### TD-012: Two CaptureInterpreter tests depend on the real current date
- **Resolution:** PLAN-009 M1. Both compare against days derived from the test's fixed `now`.
- **Evidence:** `AnchorTests/CaptureInterpreterTests.swift:24` and `:63` use `calendar.isDateInTomorrow` / `isDateInToday`. Those compare against the real current date, not the fixed test `now`. Both have been failing since the fixed date passed; this was found in the PLAN-002 baseline on 2026-12-06.
- **Impact:** a permanently red suite hides real regressions.
- **Remediation (P):** compare `draft.day` against `now`-relative dates. This is a test-only change.

### TD-013: `NotificationPreferences.maxPendingRequests` is stored but unused
- **Evidence:** since PLAN-003 step 3 the planner caps pending requests with `NotificationPlanner.pendingCap` (48). The stored property (default 24) is no longer read. It has a comment in `Models/NotificationPreferences.swift`.
- **Impact:** none at runtime. It's a dead field in the schema.
- **Remediation (P):** remove it in the next schema version (ADR-001: freeze V1, add V2 with a fixture and migration test).

### TD-014: Block reminders have no on/off setting of their own
- **Resolution:** schema V2 (PLAN-005 step 1) added `NotificationPreferences.blockRemindersEnabled` (default true). Notification settings has a "Planned blocks" toggle, and `NotificationPlanner` honors it.
- **Evidence:** PLAN-003 step 4 added block-start reminders, which are on whenever any reminder type is on and also fire in Away mode. Adding a toggle needs a new stored preference, which needs a schema version (PLAN-003 has no schema change).
- **Impact:** a user who wants gym and task reminders but no block reminders can't turn block reminders off on their own.
- **Remediation (P):** add `blockRemindersEnabled` with the next schema version, or decide that Phase 2's settings work covers it. Review after the device check.

### TD-015: Notification day attribution near midnight; repeat snooze deliveries not recorded
- **Evidence:** PLAN-003 review, findings L7 and L9.
  - The gym reminder ID and a gym skip's day come from the horizon day or `plannedFireAt`, not the training day (`NotificationPlanner.gymNotifications`, `NotificationScheduler.gymSuppressedDays`). So a block at 00:05 gets a reminder at 23:55 the day before, and skipping it suppresses the wrong day. Likewise, a fallback `gymHour` inside quiet hours moves to the next morning but keeps the earlier day's ID.
  - A snooze reuses one identifier and the original planned time, so its second delivery counts as a duplicate in `recordDeliveryIfMissing`.
- **Impact:** rare wrong-day suppression, and slightly undercounted delivery history (which matters for Phase 6 learning).
- **Remediation (P):** carry the training day in `NotificationPayload` and use it for suppression. Include the fire minute in the delivery de-duplication key for snoozes.

### TD-016: `NotificationPreferences` bedtime fields stored but unused since the sleep schedule
- **Observed:** PLAN-005 step 8, 2026-12-06.
- **Evidence:** `NotificationPreferences.bedtimeHour/bedtimeMinute` are read only once, by `SeedData.ensureSleepSchedule`, to seed `SleepSchedule`. `NotificationScheduler` overwrites the planner snapshot's bedtime with the sleep window's wind-down start, and `NotificationSettingsView` links to Sleep instead of offering its own picker.
- **Impact:** none at runtime. Two dead fields in the schema, like TD-013; a future reader could mistake them for the source of truth.
- **Remediation (P):** remove them, together with TD-013's field, in the next schema version (ADR-001). Keep the seed's fallback to the `SleepSchedule` defaults.

### TD-017: Undo notice and onboarding title squeeze or truncate at the largest text sizes
- **Resolution:** PLAN-009 M1. `AnchorNotice` stacks its actions under the message at accessibility sizes; onboarding's title and intro wrap, and its first page scrolls when it doesn't fit (checked at AX5 on iPhone 17, dark: title wraps, Continue reachable by scrolling).
- **Observed:** PLAN-005 accessibility pass, 2026-12-06, at AX5 on iPhone 17.
- **Evidence:**
  - `AnchorNotice` (undo and capture notices) keeps its action ("Undo") beside the message, so at AX5 "Paused Focus block" wraps a word per line.
  - Onboarding's title and intro truncate to "Welcome to…" and "A calm daily sy…".
  - Both predate Phase 3. The Phase 3 controls (status line, chips, Now actions, wind-down row) were fixed or checked in the same pass.
- **Impact:** readable but cramped notices; the onboarding text is cut off for users at the largest sizes.
- **Remediation (P):** stack the notice's action under the message at accessibility sizes (the `StatusLine` pattern), and let onboarding's title and intro wrap.

### TD-018: A forgotten open status keeps pushing tonight's bedtime later
- **Resolution:** your decision, 2026-12-07: "end it at wind-down with undo".
  - `ForgottenStatus.endAt` (in `Domain/StatusDomain.swift`) ends an open status with an estimate, started before its night's usual wind-down, at the later of its estimate and that wind-down, once that time has passed. A status started after wind-down is left to the check-in.
  - It is applied by `endForgottenStatusIfNeeded` at the start of every reminder refresh (the background one included) and when Today opens or becomes active.
  - Today then shows a one-time notice ("Ended Working at 21:45") with Undo. Undo reopens the status and leaves it open from then on; the "Still going?" check-in still applies.
  - Two UserDefaults keys hold the state: the pending notice and the last 20 statuses kept open.
  - Tests are in `StatusRepositoryTests`.
- **Observed:** PLAN-005 review, 2026-12-06.
- **Evidence:** `StatusEvent.busyInterval(now:)` keeps an open occupying status busy until now once its estimate has passed. `PlannerEngine.busyUntil` then counts it as late work, so the sleep window and the wind-down row move later as the clock runs. The "Still going?" check-in on Today is the only safeguard.
- **Impact:** a status left open into the evening (forgot to end "Working") makes tonight's protected sleep start later than it should, until you answer the check-in.
- **Remediation (P):** stop counting an open status past its estimate as late work after a grace period (e.g. 30 min), or end it automatically at wind-down with an undoable notice. Product decision.

### TD-019: Reading a model's `isDeleted` in Swift code doesn't reflect the stored soft-delete flag
- **Confirmed:** PLAN-009 M2, by a probe test. After `markDeleted()` on a model already in a context, reading `isDeleted` in Swift gives `false` (concrete type and `any SyncableRecord` alike) while `syncStatus` is `pendingDelete`. `#Predicate { $0.isDeleted }` does see the stored flag, so `@Query`/predicate filters are fine.
- **Wider than first noted:** `ExecutionFactsRepository` (Phase 6) read `isDeleted` on records that undo soft-deletes: status events, day exceptions, "add time" changes and house-task completions. Undone actions still fed the suggestion patterns.
- **Resolution:** PLAN-009 M2. `SyncableRecord.isSoftDeleted` (reads the sync status) replaces those reads in `ExecutionFactsRepository`, `SeedData`, `NotificationLedger`, and `ScheduleRepository`'s private helper. Tests: `testSoftDeletedSleepScheduleIsNotReused`, `testUndoneLateWorkDoesntCoverAnEveningWorkout`. Other Swift-side `isDeleted` reads (about 50) are on types that are never soft-deleted today (settings, profile, workouts, weights, skincare logs, routine steps, ledger/notification events); they're harmless now and should move to `isSoftDeleted` if those types ever get a delete.
- **Observed:** PLAN-006 step 4, 2026-12-06.
- **Evidence:** goal tests that set `isDeleted = true` and then filtered with `!$0.isDeleted` still found the record; filtering on `syncStatus != .pendingDelete` worked (`GoalRepositoryTests`). The likely cause (U) is that the read resolves to SwiftData's `PersistentModel.isDeleted`, which is only true after `context.delete`. The schedule repository already reads the sync status (`isSoftDeleted`). `SeedData` still reads `isDeleted` for `SleepSchedule`, `NotificationPreferences`, checklist items and events.
- **Impact:** none today, because those records are never soft-deleted. Any future soft delete of them would be ignored by those reads.
- **Remediation (P):** read the sync status in `SeedData` too, or rename the stored flag in a later schema version. `@Query` predicates on `isDeleted` (views) work on the stored attribute and are unaffected (U, not tested).

### TD-020: The notification ledger is never pruned
- **Observed:** PLAN-008 M3 review, 2026-12-07.
- **Evidence:** `NotificationLedger.record` adds a `NotificationEvent` (`scheduled` or `withdrawn`) per reminder and fire time; nothing removes old ones. Readers look back at most the facts window plus `NotificationLedger.lookbackDays` (about 22 days).
- **Impact:** slow growth, roughly one row per reminder per day (a few thousand a year). Fetches are date-limited, so reads stay small.
- **Remediation (P):** delete ledger entries older than about 30 days during a refresh. It removes stored rows, so it needs your OK first.

### TD-021: Follow-ups are pre-scheduled for every gym and block reminder in the next 24 hours
- **Observed:** PLAN-012 step 7 and final review, 2026-12-11.
- **Evidence:** `NotificationPlanner.plan` builds a "Still on?" copy of each gym and block reminder whose time plus 20 minutes is ahead and within `followUpHorizonHours` (24), whether or not the original has fired. A response removes it on the next refresh. `NotificationPlannerTests` cover the gap, the horizon and the answered case. A block created inside its 10-minute lead time has no first reminder (its time has passed), but can still get "Still on?" 20 minutes after that time (U, from reading the code; not tested).
- **Impact:** these reminders count about twice against the planner cap of 48 pending requests. With many blocks in a day, later reminders are dropped first. A block added late can get "Still on?" with no first reminder, which reads oddly.
- **Remediation (P):** plan the follow-up only once the original has fired, which needs a refresh at that moment (the background refresh isn't reliable), or skip follow-ups for blocks whose first reminder is already past. Needs your decision.

### TD-022: Backup alarms from earlier days can take AlarmKit slots; the per-app limit is unknown
- **Observed:** PLAN-012 final review, 2026-12-11.
- **Evidence:** backup alarms exist for the first 2 mornings only (`backupAlarmMornings`), and main alarms are scheduled first on each sync. `BriefingAlarmScheduler.sync` reconciles by minute and handles `maximumLimitReached`. A backup from an earlier day that is still scheduled can hold a slot until a sync cancels it, ahead of a newly added main alarm (U, from reading the code; not tested). AlarmKit's per-app limit is not documented and has not been measured.
- **Impact:** if the limit is low, a new main alarm could fail to schedule; the failure shows in Settings. Unknown how likely.
- **Remediation (P):** measure the limit on a device; if it is tight, drop stale backups before adding alarms.

### TD-023: Follow-ups are not moved out of quiet hours
- **Observed:** PLAN-012 step 7 review, 2026-12-11.
- **Evidence:** `NotificationPlanner.followUp(of:...)` copies the original's time plus 20 minutes. Quiet hours don't move block-timed reminders, and the follow-up isn't moved either. The same holds for the wake check and sleep question, which follow the wake time by design.
- **Impact:** a "Still on?" can land in quiet hours when its original sat near the edge. Rare.
- **Remediation (P):** decide whether follow-ups should obey quiet hours, then apply the existing delay rule.

### TD-024: The iPhone 17 simulator's own store fails to open, and it renders everything dark
- **Observed:** PLAN-012 steps 2 and 5, 2026-12-11.
- **Evidence:** on the iPhone 17 simulator the app's own default store fails to open with "unknown model version" (134504). It also does on `main`, so it is not from PLAN-012. Tests use in-memory stores and pass. The same simulator renders every screen dark; light screenshots for PLAN-012 came from an iPhone 17 Pro. Cause not investigated.
- **Impact:** the simulator's store may be a leftover from an uncommitted draft schema (see PERSISTENCE.md, "Draft schemas on a development simulator"); that is a guess (U). Devices only get committed versions.
- **Remediation (P):** investigate; erasing the simulator would clear it but is destructive to that simulator's data, so ask first.

### TD-025: The settings UI test relies on coordinate taps
- **Observed:** PLAN-012 step 5 review, 2026-12-11.
- **Evidence:** `AnchorUITests.testWakeCheckDelayAppearsOnlyWhileAskIfImUpIsOn` taps a toggle at a normalized offset (`dx: 0.93`). It passes today.
- **Impact:** a layout change could break it without a product bug.
- **Remediation (P):** use an accessibility identifier or value on the switch, as other tests do.

### TD-026: Small gaps in the sleep question and wake check
- **Observed:** PLAN-012 final review and re-review, 2026-12-11. All Verified by reading source unless noted; none is tested.
- **Evidence and impact (each Low):**
  - The in-app sheet says "That time isn't in last night" also when the night is already logged (`logSleep` returns false for an empty change), and gives no VoiceOver announcement for that line.
  - An unmarked typed "7" or "8" is read as the evening before, with no re-ask.
  - A typed bedtime uses the usual wake, not a wake moved later by a late night (`typedBedtime`).
  - The wake-check text about a failed backup alarm lags one refresh (it reads the last sync's state).
  - A third "10 more minutes" is still offered, though it does nothing (cap 2).
- **Remediation (P):** small fixes each; none needs a decision except the "7"/"8" reading, which is a product call.
