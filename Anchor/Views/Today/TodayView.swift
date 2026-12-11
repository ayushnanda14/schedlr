import SwiftUI
import SwiftData

struct TodayView: View {

    @Environment(\.modelContext) var modelContext
    @Environment(LocalSwiftDataStore.self) var store
    @Environment(UndoCoordinator.self) var undoCoordinator
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AnchorCapturePresentation.self) var capture

    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]
    @Query(
        filter: #Predicate<DailyChecklistItem> { $0.isDeleted == false },
        sort: \DailyChecklistItem.title
    ) var checklistItems: [DailyChecklistItem]
    @Query(
        filter: #Predicate<PeriodicTask> { $0.isDeleted == false },
        sort: \PeriodicTask.title
    ) private var periodicTasks: [PeriodicTask]
    @Query(filter: #Predicate<GymScheduleDay> { $0.isDeleted == false }) private var gymSchedule: [GymScheduleDay]
    @Query(
        filter: #Predicate<Exercise> { $0.isDeleted == false },
        sort: \Exercise.orderIndex
    ) var exercises: [Exercise]
    @Query(
        filter: #Predicate<WorkoutSession> { $0.isDeleted == false },
        sort: \WorkoutSession.date,
        order: .reverse
    ) var sessions: [WorkoutSession]
    /// Drives the status line (PLAN-005); writes go through `StatusRepository`.
    @Query(
        filter: #Predicate<StatusEvent> { $0.isDeleted == false && $0.endedAt == nil },
        sort: \StatusEvent.startedAt,
        order: .reverse
    ) var openStatuses: [StatusEvent]

    @State var gymExpanded = false
    @State var showWorkoutLog = false
    @State var captureNotice: String?
    /// "Going to bed" tapped before tonight's wind-down: asks first (PLAN-010).
    @State var confirmEarlyBed = false
    @State var editingItem: TodayTimelineItem?
    @State var activeProposal: PlanProposal?
    @State var previewProposal: PlanProposal?
    @State var evidenceSuggestion: RoutineSuggestion?
    @State var editingSuggestion: RoutineSuggestion?
    @State private var showNotificationSettings = false
    @State var notificationStatus: NotificationStatus?
    @State var showEvidenceDetail = false
    @State private var pendingEvidenceEdit: RoutineSuggestion?
    @State var showGlanceDetail = false
    @State var showStatusSheet = false
    @State var statusItem: TodayTimelineItem?
    /// A follow-up offer after a Now action: add the paused time, or plan what's left.
    @State var nowOffer: NowOffer?
    /// A goal session that fits today (PLAN-006, P4-C/P4-D), and the note sheet after a mock interview.
    @State var goalOffer: ProposedGoalSession?
    @State var noteTarget: SessionNoteTarget?
    /// Goals whose Today offer you dismissed, as "yyyy-MM-dd|id,id"; only today's entries count.
    @AppStorage("goalOffer.dismissed") var dismissedGoalOffers = ""
    /// Today's suggested day (PLAN-019 task 7), refreshed with the replan proposal.
    @State var dayProposal: DayProposal?
    @State var editingDay: DayProposal?
    @State var showUsualDay = false
    /// The day you tapped Not today (or Not now) on the suggested day, `yyyy-MM-dd`; the briefing reads it too.
    @AppStorage(DayPlanDismissal.key) var dismissedDayPlan = ""
    @Environment(DeepLinkInbox.self) var deepLinks: DeepLinkInbox?
    @Query(filter: #Predicate<NotificationPreferences> { $0.isDeleted == false }) var notificationPrefs: [NotificationPreferences]
    /// Drives the walk row (PLAN-016); writes go through `WalkRepository`.
    @Query(filter: #Predicate<WalkDay> { $0.isDeleted == false }) var walkDays: [WalkDay]
    /// Today's steps from the phone, while step counting is on (PLAN-016 task 5).
    @State var stepsToday: Int?
    @State var stepsRead: Task<Void, Never>?
    /// The day you tapped Done on the Morning section (PLAN-007 P5-D), `yyyy-MM-dd`.
    @AppStorage("briefing.doneDay") var briefingDoneDay = ""
    /// UI tests keep Done in memory so they never write the marker into the app's real defaults.
    @State var uiTestDoneDay = ""
    @State var morningBriefing: MorningBriefing?
    @State var morningWake: Date?
    @State var showBriefing = false
    @State var asksAboutSleep = false
    @State var showSleepQuestion = false
    @State var alarmOfferTime: Date?

    var profile: UserProfile? { profiles.first }
    var todaySplit: SplitDay { GymDay.split(schedule: gymSchedule) }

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
                            dayPlanCard(now: timeline.date)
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
                                schedule(snapshot: store.todaySnapshot(at: timeline.date, profile: profile), now: timeline.date)
                            }
                            if profile.currentMode != .away, todaySplit != .rest {
                                workoutSection
                            }
                            SmartTodayList(
                                profile: profile,
                                items: DailyChecklistItem.today(checklistItems, mode: profile.currentMode),
                                dueTasks: dueTasks,
                                now: timeline.date,
                                onToggleItem: { item in
                                    completeChecklist(item, mode: profile.currentMode)
                                },
                                onMarkTask: { task in
                                    completePeriodicTask(task)
                                },
                                walk: walkRow(on: timeline.date)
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
                .onChange(of: timeline.date) { _, date in refreshAgedDayPlan(at: date) }
            }
            .scrollDismissesKeyboard(.interactively)
            .anchorScreen()
            .toolbar(.hidden, for: .navigationBar)
            // A sheet, not a push: pushed onto Today's hidden-bar stack it re-rendered forever.
            .sheet(isPresented: $showNotificationSettings) {
                NavigationStack {
                    NotificationSettingsView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showNotificationSettings = false }
                            }
                        }
                }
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
            .sheet(item: $editingDay) { proposal in
                let coordinator = DayPlanCoordinator(store: store)
                DayPlanEditSheet(
                    proposal: proposal,
                    occupied: coordinator.occupied(now: store.clock.now),
                    window: coordinator.window(now: store.clock.now),
                    now: store.clock.now,
                    onSave: { acceptDay($0, fromEdit: true) },
                    onCancel: { editingDay = nil }
                )
            }
            .sheet(isPresented: $showUsualDay, onDismiss: refreshDayPlan) {
                NavigationStack {
                    UsualDaySettingsView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showUsualDay = false }
                                    .accessibilityIdentifier("usualDay.done")
                            }
                        }
                }
            }
            .sheet(isPresented: $showWorkoutLog) {
                WorkoutLogSheet()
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
                let usualBedtime = store.usualBedtime(before: now)
                SleepQuestionSheet(
                    usualBedtime: usualBedtime,
                    usualWake: store.usualNight(containing: usualBedtime).wake,
                    // After a night up, still up: going to bed now is last night's (P19-A).
                    onGoingToBed: store.countsAsLastNight(now) ? {
                        showSleepQuestion = false
                        goToBed()
                        refreshMorning()
                    } : nil,
                    morning: now,
                    calendar: store.clock.calendar,
                    onAnswer: logSleep
                )
            }
            .anchorDetailSheet(isPresented: $showGlanceDetail, title: "Checklist") {
                if let profile { glanceDetail(profile: profile) }
            }
            // Edit opens its screen only once this sheet is gone: pushing while it closes hung the app.
            .anchorDetailSheet(isPresented: $showEvidenceDetail, title: "Suggestion", onDismiss: openPendingEvidenceEdit) {
                if let evidenceSuggestion {
                    EvidenceSuggestionDetail(
                        suggestion: evidenceSuggestion,
                        onTry: {
                            showEvidenceDetail = false
                            acceptSuggestion(evidenceSuggestion)
                        },
                        onEdit: {
                            pendingEvidenceEdit = evidenceSuggestion
                            showEvidenceDetail = false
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
                loadSteps()
            }
            .onChange(of: notificationPrefs.first?.stepCountEnabled) { _, _ in loadSteps() }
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
                    // Only the goal offer and the suggested day: the replan proposal keeps its
                    // PLAN-005 refresh points.
                    refreshGoalOffer()
                    refreshDayPlan()
                    refreshSuggestion()
                    // Permission may have changed in iOS Settings.
                    loadNotificationStatus()
                    loadSteps()
                }
            }
        }
    }

    private func openPendingEvidenceEdit() {
        guard let suggestion = pendingEvidenceEdit else { return }
        pendingEvidenceEdit = nil
        // Reminder types are edited where they live (PLAN-008).
        if case .reminderKind = suggestion.subject {
            showNotificationSettings = true
        } else {
            editingSuggestion = suggestion
        }
    }
}

#Preview {
    TodayView()
        .anchorPreview()
}
