import SwiftUI
import SwiftData

struct TodayView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(UndoCoordinator.self) private var undoCoordinator
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AnchorCapturePresentation.self) private var capture

    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]
    @Query(
        filter: #Predicate<DailyChecklistItem> { $0.isDeleted == false },
        sort: \DailyChecklistItem.title
    ) private var checklistItems: [DailyChecklistItem]
    @Query(
        filter: #Predicate<PeriodicTask> { $0.isDeleted == false },
        sort: \PeriodicTask.title
    ) private var periodicTasks: [PeriodicTask]
    @Query(filter: #Predicate<GymScheduleDay> { $0.isDeleted == false }) private var gymSchedule: [GymScheduleDay]
    @Query(
        filter: #Predicate<Exercise> { $0.isDeleted == false },
        sort: \Exercise.orderIndex
    ) private var exercises: [Exercise]
    @Query(
        filter: #Predicate<WorkoutSession> { $0.isDeleted == false },
        sort: \WorkoutSession.date,
        order: .reverse
    ) private var sessions: [WorkoutSession]
    /// Drives the status line (PLAN-005); writes go through `StatusRepository`.
    @Query(
        filter: #Predicate<StatusEvent> { $0.isDeleted == false && $0.endedAt == nil },
        sort: \StatusEvent.startedAt,
        order: .reverse
    ) private var openStatuses: [StatusEvent]

    @State private var gymExpanded = false
    @State private var captureNotice: String?
    /// "Going to bed" tapped before tonight's wind-down: asks first (PLAN-010).
    @State private var confirmEarlyBed = false
    @State private var editingItem: TodayTimelineItem?
    @State private var activeProposal: PlanProposal?
    @State private var previewProposal: PlanProposal?
    @State private var evidenceSuggestion: RoutineSuggestion?
    @State private var editingSuggestion: RoutineSuggestion?
    @State private var showNotificationSettings = false
    @State private var notificationStatus: NotificationStatus?
    @State private var showEvidenceDetail = false
    @State private var showGlanceDetail = false
    @State private var showStatusSheet = false
    @State private var statusItem: TodayTimelineItem?
    /// A follow-up offer after a Now action: add the paused time, or plan what's left.
    @State private var nowOffer: NowOffer?
    /// A goal session that fits today (PLAN-006, P4-C/P4-D), and the note sheet after a mock interview.
    @State private var goalOffer: ProposedGoalSession?
    @State private var noteTarget: SessionNoteTarget?
    /// Goals whose Today offer you dismissed, as "yyyy-MM-dd|id,id"; only today's entries count.
    @AppStorage("goalOffer.dismissed") private var dismissedGoalOffers = ""
    @Environment(DeepLinkInbox.self) private var deepLinks: DeepLinkInbox?
    @Query(filter: #Predicate<NotificationPreferences> { $0.isDeleted == false }) private var notificationPrefs: [NotificationPreferences]
    /// The day you tapped Done on the Morning section (PLAN-007 P5-D), `yyyy-MM-dd`.
    @AppStorage("briefing.doneDay") private var briefingDoneDay = ""
    /// UI tests keep Done in memory so they never write the marker into the app's real defaults.
    @State private var uiTestDoneDay = ""
    @State private var morningBriefing: MorningBriefing?
    @State private var morningWake: Date?
    @State private var showBriefing = false
    @State private var asksAboutSleep = false
    @State private var showSleepQuestion = false
    @State private var alarmOfferTime: Date?
    private let todayComposer = TodayComposer()

    private var profile: UserProfile? { profiles.first }
    private var todaySplit: SplitDay { GymDay.split(schedule: gymSchedule) }

    private var dueTasks: [PeriodicTask] {
        guard let profile, profile.currentMode == .livingAlone else { return [] }
        return periodicTasks.filter {
            $0.activeInModes.contains(profile.currentMode) && $0.isDueTodayOrOverdue()
        }
    }

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { timeline in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        if let profile {
                            VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
                                header(profile: profile, now: timeline.date)
                                glance(profile: profile)
                            }
                            if let morningBriefing, showsMorning(at: timeline.date) {
                                MorningBriefingSection(
                                    briefing: morningBriefing,
                                    asksAboutSleep: asksAboutSleep,
                                    onAskAboutSleep: { showSleepQuestion = true },
                                    onOpen: openBriefing,
                                    onDone: { markMorningDone(at: timeline.date) }
                                )
                            }
                            noticeSlot(profile: profile, now: timeline.date)
                            if profile.currentMode != .away {
                                schedule(snapshot: todaySnapshot(at: timeline.date, profile: profile), now: timeline.date)
                            }
                            if profile.currentMode != .away, todaySplit != .rest {
                                workoutSection
                            }
                            SmartTodayList(
                                profile: profile,
                                items: checklistItems.filter { $0.applicableModes.contains(profile.currentMode) },
                                dueTasks: dueTasks,
                                now: timeline.date,
                                onToggleItem: { item in
                                    completeChecklist(item, mode: profile.currentMode)
                                },
                                onMarkTask: { task in
                                    completePeriodicTask(task)
                                }
                            )
                        } else {
                            ContentUnavailableView(
                                "No profile",
                                systemImage: "person.crop.circle.badge.exclamationmark",
                                description: Text("Complete onboarding to get started.")
                            )
                        }
                    }
                    .padding(.horizontal, AnchorSpacing.xl)
                    .padding(.top, AnchorSpacing.sm)
                    .padding(.bottom, AnchorSpacing.xl)
                }
                .scrollIndicators(.hidden)
                .anchorHardScrollEdge(.bottom)
                // Today can stay open past midnight: the Morning section follows the new day.
                .onChange(of: MorningSectionRule.dayKey(timeline.date, calendar: store.clock.calendar)) { _, _ in
                    refreshMorning()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .anchorScreen()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showNotificationSettings) {
                NotificationSettingsView()
            }
            .sheet(isPresented: Bindable(capture).showCapture) {
                QuickCaptureSheet(store: store) { confirmation in
                    handleScheduleMutation(confirmation)
                }
            }
            .sheet(item: $editingItem) { item in
                ScheduleItemEditor(store: store, item: item) { confirmation in
                    handleScheduleMutation(confirmation)
                }
            }
            .sheet(isPresented: $showStatusSheet) {
                StatusSheet(
                    current: currentStatus(at: store.clock.now),
                    onSet: { kind, title, minutes in setStatus(kind, title: title, minutes: minutes) },
                    onEnd: endStatus
                )
            }
            .sheet(item: $previewProposal) { proposal in
                ScheduleChangePreview(
                    proposal: proposal,
                    onApply: { applyProposal(proposal) },
                    onDismiss: { activeProposal = nil }
                )
            }
            .sheet(item: $noteTarget) { target in
                SessionNoteSheet(eventID: target.id, title: target.title)
            }
            .sheet(item: $editingSuggestion) { suggestion in
                let coordinator = SuggestionCoordinator(store: store)
                let prefs = coordinator.notificationPreferences()
                SuggestionEditSheet(
                    suggestion: suggestion,
                    initialGymHour: prefs.gymHour,
                    initialSnoozeMinutes: prefs.snoozeMinutes,
                    onSave: { gymHour, snoozeMinutes in
                        acceptSuggestion(
                            suggestion,
                            editedGymHour: gymHour,
                            editedSnoozeMinutes: snoozeMinutes
                        )
                        editingSuggestion = nil
                    },
                    onCancel: { editingSuggestion = nil },
                    onSaveSubject: { subject in
                        acceptSuggestion(suggestion, editedSubject: subject)
                        editingSuggestion = nil
                    }
                )
            }
            .anchorDetailSheet(isPresented: $showBriefing, title: "Morning briefing") {
                if let morningBriefing { MorningBriefingDetail(briefing: morningBriefing) }
            }
            .anchorDetailSheet(isPresented: $showSleepQuestion, title: "When did you get to sleep?") {
                let now = store.clock.now
                SleepQuestionSheet(
                    usualBedtime: store.usualBedtime(before: now),
                    morning: now,
                    calendar: store.clock.calendar,
                    onAnswer: logSleep
                )
            }
            .anchorDetailSheet(isPresented: $showGlanceDetail, title: "Checklist") {
                if let profile { glanceDetail(profile: profile) }
            }
            .anchorDetailSheet(isPresented: $showEvidenceDetail, title: "Suggestion") {
                if let evidenceSuggestion {
                    EvidenceSuggestionDetail(
                        suggestion: evidenceSuggestion,
                        onTry: {
                            showEvidenceDetail = false
                            acceptSuggestion(evidenceSuggestion)
                        },
                        onEdit: {
                            showEvidenceDetail = false
                            // Reminder types are edited where they live (PLAN-008).
                            if case .reminderKind = evidenceSuggestion.subject {
                                showNotificationSettings = true
                            } else {
                                editingSuggestion = evidenceSuggestion
                            }
                        },
                        onDismiss: {
                            showEvidenceDetail = false
                            dismissSuggestion(evidenceSuggestion)
                        }
                    )
                }
            }
            .onAppear {
                resetLateNightIfNeeded()
                showAutoEndedStatus()
                refreshNotifications()
                refreshProposal()
                refreshSuggestion()
                loadNotificationStatus()
                refreshMorning()
                consumeBriefingRequest()
            }
            .onChange(of: deepLinks?.briefingRequested) { _, _ in consumeBriefingRequest() }
            .onChange(of: profiles.isEmpty) { _, _ in
                // First launch: Today appeared before setup created the profile.
                refreshSuggestion()
                refreshMorning()
                consumeBriefingRequest()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    resetLateNightIfNeeded()
                    showAutoEndedStatus()
                    refreshMorning()
                    refreshNotifications()
                    // Only the goal offer: the replan proposal keeps its PLAN-005 refresh points.
                    refreshGoalOffer()
                    refreshSuggestion()
                    // Permission may have changed in iOS Settings.
                    loadNotificationStatus()
                }
            }
        }
    }

    // MARK: - Header

    private func header(profile: UserProfile, now: Date) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
            Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(AnchorFont.display)
                .foregroundStyle(AnchorColor.textPrimary)
                .minimumScaleFactor(0.7)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            // Stacks at large text sizes so the mode name never breaks mid-word.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AnchorSpacing.xs) {
                    dayLabelText(profile: profile)
                    Text("·")
                        .font(AnchorFont.subheadline)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .accessibilityHidden(true)
                    modeMenu(profile: profile).fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    dayLabelText(profile: profile)
                    modeMenu(profile: profile)
                }
            }
        }
        .padding(.top, AnchorSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Glance

    private func glanceItems(profile: UserProfile) -> [DailyChecklistItem] {
        checklistItems.filter { $0.applicableModes.contains(profile.currentMode) }
    }

    /// Two glanceable figures; tapping them opens the checklist breakdown.
    @ViewBuilder
    private func glance(profile: UserProfile) -> some View {
        let items = glanceItems(profile: profile)
        let summary = TodayGlance(items: items.map {
            .init(title: $0.title, isDone: $0.isCompletedToday(), streakDays: $0.streakCount)
        })
        if summary.total > 0 {
            Button { showGlanceDetail = true } label: {
                AnchorMetricStrip {
                    AnchorMetric(
                        label: "Checklist",
                        value: "\(summary.done)/\(summary.total)",
                        context: summary.remaining == 0 ? "All done" : "\(summary.remaining) left",
                        contextTone: summary.remaining == 0 ? .accent : .neutral
                    )
                    AnchorMetric(
                        label: "Best streak",
                        value: "\(summary.bestStreak?.days ?? 0)",
                        unit: summary.bestStreak?.days == 1 ? "day" : "days",
                        context: summary.bestStreak?.title ?? "Starts with today"
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens today's checklist breakdown")
            .accessibilityIdentifier("today.glance")
        }
    }

    private func glanceDetail(profile: UserProfile) -> some View {
        let items = glanceItems(profile: profile).sorted { $0.streakCount > $1.streakCount }
        return VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "Today's checklist")
            ForEach(items, id: \.persistentModelID) { item in
                AnchorRow(
                    title: item.title,
                    detail: item.streakCount > 0 ? "\(item.streakCount)-day streak" : "No streak yet",
                    isDimmed: item.isCompletedToday()
                ) {
                    if item.isCompletedToday() {
                        StatusPill(text: "Done", tone: .accent)
                    }
                }
                AnchorHairline()
            }
            Text("A streak counts consecutive days an item was completed. Undoing a completion removes it from the count.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
                .padding(.top, AnchorSpacing.lg)
        }
    }

    private func dayLabelText(profile: UserProfile) -> some View {
        Text(dayLabel(profile: profile))
            .font(AnchorFont.subheadline)
            .foregroundStyle(AnchorColor.textSecondary)
    }

    private func dayLabel(profile: UserProfile) -> String {
        if profile.currentMode == .away { return "Away" }
        return todaySplit == .rest ? "Rest day" : "\(todaySplit.displayName) day"
    }

    /// Mode stays on Today (PLAN-004 navigation map), as a quiet menu instead of a picker.
    private func modeMenu(profile: UserProfile) -> some View {
        Menu {
            Picker("Mode", selection: Binding(
                get: { profile.currentMode },
                set: { newMode in
                    profile.currentMode = newMode
                    store.persist(profile)
                    refreshNotifications()
                }
            )) {
                ForEach(AppMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
        } label: {
            HStack(spacing: 2) {
                Text(profile.currentMode.displayName)
                Image(systemName: "chevron.up.chevron.down")
                    .font(AnchorFont.caption)
                    .accessibilityHidden(true)
            }
            .font(AnchorFont.subheadlineEmphasized)
            .foregroundStyle(AnchorColor.accentStrong)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Mode")
        .accessibilityValue(profile.currentMode.displayName)
        .accessibilityIdentifier("today.mode")
    }

    // MARK: - Notice slot

    /// Notices fall into three independent groups, so feedback never hides a state that needs
    /// the user (PLAN-004 review): reminders being off; feedback on the last action (undo, or a
    /// capture result); and one planning suggestion (a proposed change, an experiment, or
    /// schedule pressure). Each group shows at most one notice.
    @ViewBuilder
    private func noticeSlot(profile: UserProfile, now: Date) -> some View {
        let planning = profile.currentMode != .away
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            if notificationStatus?.needsAttention == true {
                RemindersOffBanner()
            }
            if showsAlarmOffer {
                AnchorNotice(
                    systemImage: "alarm",
                    message: BriefingAlarmOfferCopy.cardMessage(at: alarmOfferTime),
                    tone: .accent,
                    secondaryActionTitle: "Not now",
                    secondaryAction: { answerAlarmOffer(allow: false) },
                    actionTitle: "Allow",
                    action: { answerAlarmOffer(allow: true) }
                )
                .accessibilityIdentifier("today.alarmOffer")
            }
            feedbackNotice
            if planning {
                planningNotice(now: now)
            }
        }
    }

    // MARK: - Morning briefing (PLAN-007)

    private var morningDoneDay: String { LaunchMode.isUITesting ? uiTestDoneDay : briefingDoneDay }

    private func markMorningDone(at now: Date) {
        let key = MorningSectionRule.dayKey(now, calendar: store.clock.calendar)
        if LaunchMode.isUITesting { uiTestDoneDay = key } else { briefingDoneDay = key }
    }

    private func showsMorning(at now: Date) -> Bool {
        let enabled = notificationPrefs.first?.briefingEnabled ?? true
        if LaunchMode.forcesMorningSection {
            return enabled && morningDoneDay != MorningSectionRule.dayKey(now, calendar: store.clock.calendar)
        }
        guard let morningWake else { return false }
        return MorningSectionRule(calendar: store.clock.calendar).isVisible(
            now: now,
            wake: morningWake,
            enabled: enabled,
            doneDay: morningDoneDay
        )
    }

    /// Recomputed on appear and on return to the app; the sheet recomputes when it opens.
    private func refreshMorning() {
        let now = store.clock.now
        morningWake = store.briefingNight(endingOn: now).wake
        morningBriefing = store.morningBriefing(for: now, now: now)
        alarmOfferTime = showsAlarmOffer ? store.nextBriefingTime(now: now) : nil
        asksAboutSleep = store.needsSleepAnswer(now: now)
    }

    /// False when nothing was logged (a time outside last night), so the sheet stays open.
    private func logSleep(at bedtime: Date) -> Bool {
        let change = store.logBedtime(at: bedtime)
        guard !change.isEmpty else { return false }
        showSleepQuestion = false
        let time = bedtime.formatted(date: .omitted, time: .shortened)
        registerStatusUndo(change, message: "Slept at \(time)")
        refreshMorning()
        return true
    }

    private func openBriefing() {
        let now = store.clock.now
        morningBriefing = store.morningBriefing(for: now, now: now)
        store.recordBriefingOpenedInApp(now: now)
        showBriefing = true
    }

    /// Waits for setup to finish (Today has no content before a profile exists). Read-only detail
    /// sheets give way to the briefing; an open editor isn't interrupted, and Today with its
    /// Morning section is underneath it.
    private func consumeBriefingRequest() {
        guard deepLinks?.briefingRequested == true, profile != nil else { return }
        deepLinks?.briefingRequested = false
        let editing = showStatusSheet || capture.showCapture || editingItem != nil || previewProposal != nil
            || noteTarget != nil || editingSuggestion != nil
        guard !editing else { return }
        if showGlanceDetail || showEvidenceDetail {
            showGlanceDetail = false
            showEvidenceDetail = false
            // Present after the other sheet has gone; SwiftUI drops a sheet presented mid-dismissal.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                openBriefing()
            }
        } else {
            openBriefing()
        }
    }

    /// The one-time alarm card, for installs that had Anchor before the briefing (new installs
    /// answer it as the last setup step). Not shown once alarms are already allowed.
    private var showsAlarmOffer: Bool {
        guard let prefs = notificationPrefs.first else { return false }
        return prefs.briefingEnabled && prefs.briefingAlarmEnabled && !prefs.briefingAlarmCardAnswered
            && BriefingAlarmScheduler.systemClient?.authorization != .authorized
    }

    private func answerAlarmOffer(allow: Bool) {
        let context = modelContext
        Task {
            await BriefingAlarmScheduler.answerOffer(allow: allow, context: context)
            refreshMorning()
        }
    }

    @ViewBuilder
    private var feedbackNotice: some View {
        if let token = undoCoordinator.token {
            AnchorNotice(systemImage: "arrow.uturn.backward", message: token.message, tone: .accent, actionTitle: "Undo") {
                undoCoordinator.undo(using: store)
                refreshMorning()
                // An offer follows the action just undone; acting on it now would double-book.
                nowOffer = nil
                refreshProposal()
                refreshSuggestion()
            }
            .accessibilityIdentifier("undo.banner")
        } else if let captureNotice {
            AnchorNotice(systemImage: "checkmark", message: captureNotice)
                .accessibilityIdentifier("today.captureNotice")
        }
    }

    @ViewBuilder
    private func planningNotice(now: Date) -> some View {
        if let nowOffer {
            AnchorNotice(systemImage: "clock.arrow.circlepath", message: nowOffer.message, tone: .accent, actionTitle: nowOffer.actionTitle) {
                accept(nowOffer)
            }
            .accessibilityIdentifier("today.nowOffer")
        } else if let activeProposal {
            AnchorNotice(systemImage: "arrow.triangle.swap", message: activeProposal.reason, tone: .accent, actionTitle: "Review") {
                previewProposal = activeProposal
            }
            .accessibilityIdentifier("proposal.notice")
        } else if let goalOffer {
            AnchorNotice(
                systemImage: "target",
                message: goalOfferMessage(goalOffer),
                tone: .accent,
                secondaryActionTitle: "Not now",
                secondaryAction: { dismissGoalOffer(goalOffer) },
                actionTitle: "Add",
                action: { acceptGoalOffer(goalOffer) }
            )
            .accessibilityIdentifier("today.goalOffer")
        } else if let evidenceSuggestion {
            AnchorNotice(systemImage: "lightbulb", message: evidenceSuggestion.title, tone: .accent, actionTitle: "Review") {
                showEvidenceDetail = true
            }
            .accessibilityIdentifier("evidence.notice")
        } else if let summary = pressureSummary(at: now) {
            AnchorNotice(systemImage: "gauge.with.dots.needle.67percent", message: summary, tone: .attention, actionTitle: "Replan") {
                refreshProposal()
                if let activeProposal {
                    previewProposal = activeProposal
                } else {
                    captureNotice = "Nothing needs to move."
                }
            }
            .accessibilityIdentifier("pressure.summary")
        }
    }

    // MARK: - Now / Next / Later

    @ViewBuilder
    private func schedule(snapshot: TodaySnapshot, now: Date) -> some View {
        StatusLine(
            status: currentStatus(at: now),
            now: now,
            onOpen: {
                statusItem = snapshot.current
                showStatusSheet = true
            },
            onStillGoing: stillGoing,
            onEnd: endStatus,
            onResume: { resume(item: snapshot.current) }
        )
        if let current = snapshot.current {
            nowItem(current, now: now)
        } else if !snapshot.hasAnyPlannedItems {
            AnchorEmptyState(
                systemImage: "sun.max",
                title: "Nothing planned right now",
                message: "Your next block will show here. Add one, or enjoy the gap.",
                actionTitle: "Add to today"
            ) {
                capture.showCapture = true
            }
            .accessibilityIdentifier("today.emptyCapture")
        }

        if let next = snapshot.next {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Next")
                timelineRow(next, state: .upcoming)
            }
        }

        let night = ProposalCoordinator(repository: store, clock: store.clock).tonight(now: now)
        // After midnight, before the usual wake, "tonight" is the night already under way.
        let afterMidnight = store.usualNightDay(containing: now) < store.clock.calendar.startOfDay(for: now)
        if night.windDownStart <= now || afterMidnight {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Tonight")
                windDownRow(afterMidnight ? store.usualNight(containing: now) : night, now: now, identifier: "today.tonight")
            }
        }
        if !snapshot.later.isEmpty || night.windDownStart > now {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Later")
                ForEach(snapshot.later) { item in
                    timelineRow(item, state: .upcoming)
                }
                if night.windDownStart > now {
                    // After midnight the night under way has the button; this evening's row doesn't.
                    windDownRow(night, now: now, offersBed: !afterMidnight)
                }
            }
        }
    }

    private func nowItem(_ item: TodayTimelineItem, now: Date) -> some View {
        AnchorNowCard(
            title: item.title,
            timeRange: [item.goalContext, timeRangeText(item) ?? item.detail, remainingCopy(for: item)].compactMap { $0 }.joined(separator: " · "),
            progress: item.progress(at: now)
        ) {
            if item.timeBlockID != nil, item.kind != .buffer {
                Button("Done") { completeTimelineItem(item) }
                    .buttonStyle(.anchorPrimary)
                    .accessibilityIdentifier("today.completeCurrent")
            }
            Menu {
                if item.timeBlockID != nil, item.kind != .buffer {
                    Button("Add 15 min") { extend(item, by: 15) }
                    Button("Add 30 min") { extend(item, by: 30) }
                    Button("Pause") { pause(item) }
                    Button("Done for now") { doneForNow(item) }
                    Divider()
                }
                Button("Edit or move…") { editingItem = item }
            } label: {
                Text("Adjust")
            }
            .buttonStyle(.anchorSecondary)
            .accessibilityHint(item.timeBlockID != nil && item.kind != .buffer
                ? "Add time, pause, stop for now, or edit"
                : "Edit or move")
            .accessibilityIdentifier("today.adjustCurrent")
            if item.kind != .buffer {
                Menu {
                    Button("I'm not doing \(item.plannedTitle ?? item.title)") {
                        correctCurrent(item, .notThis)
                    }
                    Button("I'm cleaning") { correctCurrent(item, .cleaning) }
                    Button("I'm outside") { correctCurrent(item, .outside) }
                    Button("I'm doing something else") { correctCurrent(item, .other) }
                } label: {
                    Text("Not this")
                        .font(AnchorFont.subheadlineEmphasized)
                        .foregroundStyle(AnchorColor.accentStrong)
                        .padding(.horizontal, AnchorSpacing.xs)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("today.correctCurrent")
            }
        }
        .contextMenu { shiftMenu(item) }
    }

    /// Tonight's protected sleep, so the end of the plannable day is visible (PLAN-005), with
    /// "Going to bed" (PLAN-010). Once you've gone to bed it says since when.
    @ViewBuilder
    private func windDownRow(_ night: SleepWindow, now: Date, offersBed: Bool = true, identifier: String = "today.windDown") -> some View {
        let time = { (date: Date) in date.formatted(date: .omitted, time: .shortened) }
        let detail = night.bedtimeMoved
            ? "Bed \(time(night.bedtime)), later after a late finish"
            : "Bed \(time(night.bedtime)) · up \(time(night.wake))"
        if !offersBed {
            AnchorTimeBlockRow(time: time(night.windDownStart), title: "Wind-down", detail: detail, state: .upcoming)
            .accessibilityIdentifier(identifier)
        } else if let since = store.inBedSince(now: now) {
            AnchorTimeBlockRow(time: time(since), title: "In bed", detail: "Usual bed \(time(night.bedtime))", state: .current)
                .accessibilityIdentifier("today.inBed")
        } else {
            AnchorTimeBlockRow(
                time: time(night.windDownStart),
                title: "Wind-down",
                detail: detail,
                state: night.windDownStart > now ? .upcoming : .current
            ) {
                Button("Going to bed") {
                    if now < night.windDownStart {
                        confirmEarlyBed = true
                    } else {
                        goToBed()
                    }
                }
                .buttonStyle(.anchorQuiet)
                .accessibilityIdentifier("today.goingToBed")
            }
            .accessibilityIdentifier(identifier)
            .confirmationDialog(
                "Going to bed now?",
                isPresented: $confirmEarlyBed,
                titleVisibility: .visible
            ) {
                Button("Yes, going to bed") { goToBed() }
                Button("Not yet", role: .cancel) {}
            } message: {
                Text("It's before wind-down (\(time(night.windDownStart))). Anchor will log your bedtime now and skip tonight's bedtime reminder.")
            }
        }
    }

    private func goToBed() {
        let change = store.goToBed()
        let time = store.clock.now.formatted(date: .omitted, time: .shortened)
        registerStatusUndo(change, message: "In bed at \(time)")
    }

    private func timelineRow(_ item: TodayTimelineItem, state: AnchorTimeState) -> some View {
        Button {
            editingItem = item
        } label: {
            AnchorTimeBlockRow(
                time: item.startAt?.formatted(date: .omitted, time: .shortened) ?? "Any time",
                title: item.title,
                detail: [item.durationMinutes.map(TodayFormat.duration(minutes:)) ?? item.detail, item.goalContext]
                    .compactMap { $0 }.joined(separator: " · "),
                state: state
            ) {
                if item.kind == .dayException {
                    StatusPill(text: "Exception", tone: .attention)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens edit and remove")
        .contextMenu { shiftMenu(item) }
    }

    @ViewBuilder
    private func shiftMenu(_ item: TodayTimelineItem) -> some View {
        Button("Edit") { editingItem = item }
        if item.timeBlockID != nil, item.kind != .buffer {
            Button("Mark done") { completeTimelineItem(item) }
        }
        Button("Snooze 30 min") { shift(item, .snooze) }
        Button("Move to tonight") { shift(item, .tonight) }
        Button("Move to tomorrow") { shift(item, .tomorrow) }
        Button("Remove", role: .destructive) {
            let confirmation = CaptureCoordinator(repository: store, clock: store.clock).remove(item)
            handleScheduleMutation(confirmation)
        }
    }

    private func remainingCopy(for item: TodayTimelineItem) -> String? {
        guard let end = item.endAt else { return nil }
        let now = store.clock.now
        guard end > now else { return nil }
        let minutes = max(store.clock.calendar.dateComponents([.minute], from: now, to: end).minute ?? 1, 1)
        return "\(TodayFormat.duration(minutes: minutes)) left"
    }

    /// "3:30 – 5:00 AM"-style range for the Now item; nil for unscheduled items.
    private func timeRangeText(_ item: TodayTimelineItem) -> String? {
        guard let start = item.startAt, let end = item.endAt else { return nil }
        return (start..<end).formatted(.interval.hour().minute())
    }

    // MARK: - Workout

    /// Today's lifts, logged in place; the full Workout screen is under Plan.
    private var workoutSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "Workout")
            DisclosureGroup(isExpanded: $gymExpanded) {
                CompactGymLogger(
                    split: todaySplit,
                    exercises: exercises,
                    sessions: sessions,
                    onEnsureSession: {
                        store.ensureWorkoutSession(splitDay: todaySplit, notes: nil)
                    }
                )
                .padding(.top, AnchorSpacing.sm)
            } label: {
                AnchorRow(systemImage: "dumbbell", title: "Log today's lifts", detail: todaySplit.displayName)
            }
            .tint(AnchorColor.textSecondary)
            .accessibilityIdentifier("today.logLifts")
        }
    }

    private func todaySnapshot(at now: Date, profile: UserProfile) -> TodaySnapshot {
        let calendar = store.clock.calendar
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? now
        let dayInterval = DateInterval(start: start, end: end)

        // Away mode intentionally suppresses timeline interpretation.
        if profile.currentMode == .away {
            return TodaySnapshot(now: now, current: nil, next: nil, later: [])
        }

        let activities = store.fetchActivities()
        let planTasks = store.fetchPlanTasks(includeClosed: false)
        let blocks = store.fetchTimeBlocks(overlapping: dayInterval)
        let exceptions = store.fetchExceptions(overlapping: dayInterval)

        return todayComposer.compose(
            now: now,
            activities: activities,
            planTasks: planTasks,
            timeBlocks: blocks,
            exceptions: exceptions,
            completedTimeBlockIDs: store.completedTimeBlockIDs(on: now),
            currentOverride: store.currentActivityOverride(for: nil),
            goalTopicTitles: store.goalTopicTitles()
        )
    }

    private func pressureSummary(at now: Date) -> String? {
        ProposalCoordinator(repository: store, clock: store.clock)
            .currentPressure(now: now)
            .summary
    }

    private func handleScheduleMutation(_ confirmation: CaptureConfirmation) {
        captureNotice = confirmation.conflictWarning ?? confirmation.summary
        undoCoordinator.clear()
        refreshProposal()
    }

    private func completeChecklist(_ item: DailyChecklistItem, mode: AppMode) {
        let completing = !item.isCompletedToday()
        store.toggleChecklistItem(itemID: item.id, mode: mode)
        captureNotice = nil
        if completing {
            undoCoordinator.register(UndoToken(message: "Marked complete", kind: .checklist(item.id)))
        } else {
            undoCoordinator.clear()
            captureNotice = "Undone"
        }
    }

    private func completePeriodicTask(_ task: PeriodicTask) {
        let result = store.logPeriodicTaskCompletion(taskID: task.id)
        captureNotice = nil
        if result == .completed {
            undoCoordinator.register(UndoToken(message: "Marked complete", kind: .periodicTask(task.id)))
        }
    }

    private func completeTimelineItem(_ item: TodayTimelineItem) {
        let result = store.logActivityCompletion(item: item)
        captureNotice = nil
        if result == .completed, let event = store.latestActivityEvent(kind: .completed, matching: item) {
            undoCoordinator.register(UndoToken(message: "Marked complete", kind: .activityEvent(event.id)))
            if item.goalSessionKind == .mockInterview {
                noteTarget = SessionNoteTarget(id: event.id, title: item.title)
            }
        }
        refreshGoalOffer()
    }

    private func correctCurrent(_ item: TodayTimelineItem, _ actual: CurrentActivityKind) {
        let result = store.logActivityCorrection(item: item, actual: actual)
        captureNotice = nil
        if result == .completed, let event = store.latestActivityEvent(kind: .corrected, matching: item) {
            undoCoordinator.register(UndoToken(
                message: "Now: \(actual.displayName)",
                kind: .activityEvent(event.id)
            ))
        }
    }

    private func shift(_ item: TodayTimelineItem, _ kind: ScheduleShift) {
        let beforeStart = item.startAt
        let beforeEnd = item.endAt
        do {
            _ = try CaptureCoordinator(repository: store, clock: store.clock).shift(item, kind)
            let message: String
            switch kind {
            case .snooze: message = "Moved 30 minutes later."
            case .tonight: message = "Moved to tonight."
            case .tomorrow: message = "Moved to tomorrow."
            }
            undoCoordinator.register(UndoToken(
                message: message,
                kind: .scheduleShift(item: item, beforeStart: beforeStart, beforeEnd: beforeEnd)
            ))
            captureNotice = nil
            refreshProposal()
            Haptics.light()
        } catch {
            captureNotice = error.localizedDescription
        }
    }

    // MARK: - Status (PLAN-005)

    private func currentStatus(at now: Date) -> StatusEvent? {
        // `now` is the minute boundary from TimelineView; a status set seconds ago starts after it.
        // Statuses never start in the future, so no start check is needed.
        openStatuses.first { $0.syncStatusRaw != SyncStatus.pendingDelete.rawValue }
    }

    private func setStatus(_ kind: StatusKind, title: String, minutes: Int?) {
        let change = store.startStatus(kind, customTitle: title, expectedMinutes: minutes, item: statusItem)
        let name = kind == .custom && !title.isEmpty ? title : kind.displayName
        registerStatusUndo(change, message: change.completionEventID == nil ? "Now: \(name)" : "Now: \(name). Workout marked done.")
    }

    private func endStatus() {
        guard let status = currentStatus(at: store.clock.now) else { return }
        let title = status.title
        registerStatusUndo(store.endCurrentStatus(), message: "Ended \(title)")
    }

    private func stillGoing(_ minutes: Int) {
        registerStatusUndo(store.extendCurrentStatus(byMinutes: minutes), message: "Added \(minutes) min")
    }

    // MARK: - Now actions (PLAN-005)

    private func extend(_ item: TodayTimelineItem, by minutes: Int) {
        runNowAction("Added \(minutes) min to \(item.title)") {
            try NowActions(store: store).extend(item, byMinutes: minutes)
        }
    }

    private func pause(_ item: TodayTimelineItem) {
        runNowAction("Paused \(item.title)") { NowActions(store: store).pause(item) }
    }

    private func resume(item: TodayTimelineItem?) {
        guard let result = NowActions(store: store).resume() else { return }
        let message = result.pausedMinutes < 1
            ? "Resumed"
            : "Resumed after \(TodayFormat.duration(minutes: result.pausedMinutes))"
        registerNowUndo(result.change, message: message)
        // Offer the paused time only to the item that was paused, if it is still the one in Now.
        if let item, let paused = result.pausedBlockID, item.timeBlockID == paused, result.pausedMinutes >= 5 {
            nowOffer = .extend(item: item, minutes: result.pausedMinutes)
        }
    }

    private func doneForNow(_ item: TodayTimelineItem) {
        do {
            let result = try NowActions(store: store).doneForNow(item)
            registerNowUndo(result.change, message: "\(item.title): done for now")
            if result.remainingMinutes >= 5 {
                nowOffer = .scheduleRest(item: item, minutes: result.remainingMinutes)
            }
        } catch {
            captureNotice = "Done for now works while an item is in progress."
        }
    }

    private func accept(_ offer: NowOffer) {
        nowOffer = nil
        switch offer {
        case .extend(let item, let minutes):
            extend(item, by: minutes)
        case .scheduleRest(let item, let minutes):
            do {
                if let rest = try NowActions(store: store).scheduleRest(of: item, minutes: minutes) {
                    let time = rest.startAt.formatted(date: .omitted, time: .shortened)
                    let when = store.clock.calendar.isDate(rest.startAt, inSameDayAs: store.clock.now)
                        ? "today at \(time)"
                        : "tomorrow at \(time)"
                    registerNowUndo(rest.change, message: "Rest of \(item.title) planned for \(when)")
                } else {
                    captureNotice = "No free time today or tomorrow for the rest of \(item.title)."
                }
            } catch {
                captureNotice = error.localizedDescription
            }
        }
    }

    private func runNowAction(_ message: String, _ action: () throws -> NowActionChange) {
        do {
            registerNowUndo(try action(), message: message)
        } catch {
            captureNotice = error.localizedDescription
        }
    }

    private func registerNowUndo(_ change: NowActionChange, message: String) {
        undoCoordinator.register(UndoToken(message: message, kind: .nowAction(change)))
        nowOffer = nil
        captureNotice = nil
        refreshProposal()
        Haptics.light()
    }

    /// TD-018: a status left running past wind-down ends there; say so once, with Undo.
    private func showAutoEndedStatus() {
        store.endForgottenStatusIfNeeded()
        // Another Undo is showing: keep the notice for later rather than replace it.
        guard undoCoordinator.token == nil, let status = store.takeAutoEndedStatusNotice(), let endedAt = status.endedAt else { return }
        let time = endedAt.formatted(date: .omitted, time: .shortened)
        undoCoordinator.register(UndoToken(message: "Ended \(status.title) at \(time)", kind: .autoEndedStatus(status.id)))
    }

    private func registerStatusUndo(_ change: StatusChange, message: String) {
        guard !change.isEmpty else { return }
        undoCoordinator.register(UndoToken(message: message, kind: .status(change)))
        nowOffer = nil
        captureNotice = nil
        refreshProposal()
        Haptics.light()
    }

    // MARK: - Goal offer (PLAN-006)

    private func refreshGoalOffer() {
        guard let profile, profile.currentMode != .away else {
            goalOffer = nil
            return
        }
        goalOffer = GoalCoordinator(store: store).todayOffer(now: store.clock.now, excluding: dismissedGoalIDsToday)
    }

    private func goalOfferMessage(_ offer: ProposedGoalSession) -> String {
        let minutes = Int(offer.endAt.timeIntervalSince(offer.startAt) / 60)
        let time = offer.startAt.formatted(date: .omitted, time: .shortened)
        return "\(TodayFormat.duration(minutes: minutes)) of \(offer.title) fits at \(time). Add it?"
    }

    private func acceptGoalOffer(_ shown: ProposedGoalSession) {
        // The offer may have been on screen for hours; plan it again from now and only add it
        // if the same goal still has a slot today (PLAN-006 review).
        let coordinator = GoalCoordinator(store: store)
        guard let offer = coordinator.todayOffer(now: store.clock.now, excluding: dismissedGoalIDsToday),
              offer.goalID == shown.goalID, offer.startAt == shown.startAt else {
            refreshGoalOffer()
            captureNotice = "Your day changed, so nothing was added. Check the new suggestion."
            return
        }
        goalOffer = nil
        do {
            let created = try coordinator.apply(GoalWeekPlan(sessions: [offer], unfit: [:]))
            undoCoordinator.register(UndoToken(message: "Added \(offer.title) at \(offer.startAt.formatted(date: .omitted, time: .shortened))", kind: .goalSessions(created)))
            captureNotice = nil
            Haptics.light()
        } catch {
            captureNotice = "Couldn't add the session. Nothing was changed."
        }
        refreshProposal()
    }

    /// "Not now" hides this goal's offer until tomorrow; ignoring it is fine too.
    private func dismissGoalOffer(_ offer: ProposedGoalSession) {
        dismissedGoalOffers = GoalOfferDismissals.adding(
            offer.goalID, to: dismissedGoalOffers, on: store.clock.now, calendar: store.clock.calendar
        )
        refreshGoalOffer()
    }

    private var dismissedGoalIDsToday: Set<UUID> {
        GoalOfferDismissals.dismissed(in: dismissedGoalOffers, on: store.clock.now, calendar: store.clock.calendar)
    }

    private func refreshProposal() {
        refreshGoalOffer()
        guard let profile, profile.currentMode != .away else {
            activeProposal = nil
            return
        }
        activeProposal = ProposalCoordinator(repository: store, clock: store.clock)
            .makeProposal(now: store.clock.now)
    }

    private func refreshSuggestion() {
        guard let profile, profile.currentMode != .away else {
            evidenceSuggestion = nil
            return
        }
        evidenceSuggestion = SuggestionCoordinator(store: store).evaluate()
    }

    private func acceptSuggestion(
        _ suggestion: RoutineSuggestion,
        editedGymHour: Int? = nil,
        editedSnoozeMinutes: Int? = nil,
        editedSubject: ObservationSubject? = nil
    ) {
        let token = SuggestionCoordinator(store: store).accept(
            suggestion,
            editedGymHour: editedGymHour,
            editedSnoozeMinutes: editedSnoozeMinutes,
            editedSubject: editedSubject
        )
        if SuggestionCoordinator.changedNothing(token) {
            // Nothing to undo: say so instead of offering Undo.
            evidenceSuggestion = nil
            captureNotice = token.message
            if SuggestionCoordinator.goalChanged(token) { refreshSuggestion() }
            return
        }
        undoCoordinator.register(token)
        captureNotice = nil
        evidenceSuggestion = nil
        Haptics.light()
    }

    private func dismissSuggestion(_ suggestion: RoutineSuggestion) {
        SuggestionCoordinator(store: store).dismiss(suggestion)
        evidenceSuggestion = nil
    }

    private func applyProposal(_ proposal: PlanProposal) {
        do {
            let applied = try ProposalCoordinator(repository: store, clock: store.clock).apply(proposal)
            undoCoordinator.register(UndoToken(message: applied.reason, kind: .proposal(applied)))
            activeProposal = nil
            captureNotice = nil
            Haptics.light()
        } catch {
            captureNotice = error.localizedDescription
        }
    }

    private func resetLateNightIfNeeded() {
        guard let profile else { return }
        profile.resetLateNightIfNeeded()
        modelContext.saveLogged()
    }

    private func loadNotificationStatus() {
        Task { notificationStatus = await NotificationScheduler.status(context: modelContext) }
    }

    private func refreshNotifications() {
        NotificationScheduler.refreshSoon(context: modelContext)
    }
}

/// Above the tabs on Today: the late-night switch and quick capture, kept compact.
struct TodayBottomBar: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AnchorCapturePresentation.self) private var capture
    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]

    private var profile: UserProfile? { profiles.first }

    var body: some View {
        HStack(alignment: .center, spacing: AnchorSpacing.md) {
            if let profile, profile.currentMode != .away {
                lateNightButton(profile: profile)
            }
            Spacer(minLength: 0)
            Button {
                capture.showCapture = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(AnchorColor.onInk)
                    .frame(width: 36, height: 36)
                    .background(AnchorColor.textPrimary, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add to today")
            .accessibilityIdentifier(AnchorAID.todayAdd)
        }
        .padding(.leading, AnchorSpacing.lg)
        .padding(.trailing, AnchorSpacing.xs)
    }

    /// A quiet toggle: a moon and "Running late", sage when on.
    private func lateNightButton(profile: UserProfile) -> some View {
        let isOn = profile.lateNightModeActiveToday
        return Button {
            if isOn {
                profile.lateNightModeActiveToday = false
                profile.lateNightActivatedOn = nil
                profile.markDirty()
            } else {
                profile.activateLateNightMode()
            }
            modelContext.saveLogged()
            NotificationScheduler.refreshSoon(context: modelContext)
            Haptics.light()
        } label: {
            HStack(spacing: AnchorSpacing.sm) {
                Image(systemName: isOn ? "moon.fill" : "moon")
                    .accessibilityHidden(true)
                Text(isOn ? "Running late · evening shortened" : "Running late tonight")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(AnchorFont.subheadline)
            .foregroundStyle(isOn ? AnchorColor.accentStrong : AnchorColor.textSecondary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Running late tonight")
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityHint("Moves leftover evening items out of the current list")
        .accessibilityIdentifier("today.lateNight")
    }
}

#Preview {
    TodayView()
        .anchorPreview()
}

/// The completion a session note is written against (PLAN-006, P4-E).
struct SessionNoteTarget: Identifiable {
    var id: UUID
    var title: String
}
