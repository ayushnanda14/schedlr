import SwiftUI
import SwiftData

/// One goal (PLAN-006 step 5): this week's progress, "Plan this week", what's coming up,
/// topics and revision, milestones and notes. Fitness links to the Workout screen.
struct GoalDetailView: View {
    let goalID: UUID

    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(UndoCoordinator.self) private var undoCoordinator
    @Environment(\.dismiss) private var dismiss
    // Observed so the screen refreshes when anything it shows changes.
    @Query private var goals: [Goal]
    @Query private var topics: [GoalTopic]
    @Query private var milestones: [GoalMilestone]
    @Query private var blocks: [TimeBlock]
    @Query private var events: [ActivityCompletionEvent]
    @State private var plan: GoalWeekPlan?
    @State private var editing: GoalDraft?
    @State private var newTopic = ""
    @State private var newMilestone = ""
    @State private var confirmDelete = false
    @State private var notice: String?

    var body: some View {
        if let goal = store.goal(id: goalID) {
            content(goal)
        } else {
            AnchorEmptyState(systemImage: "target", title: "Goal removed", message: "This goal no longer exists.")
                .padding(AnchorSpacing.xl)
        }
    }

    private func content(_ goal: Goal) -> some View {
        let now = store.clock.now
        let progress = store.weekProgress(for: goal, now: now)
        let calendar = store.clock.calendar
        return ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.section) {
                AnchorPageHeader(
                    eyebrow: goal.kind.displayName,
                    title: goal.title,
                    detail: GoalFormat.target(goal, calendar: calendar)
                        + (goal.targetDate.map { " · by " + $0.formatted(date: .abbreviated, time: .omitted) } ?? "")
                )
                weekSection(goal, progress: progress)
                feedback
                upcomingSection(goal, now: now)
                if goal.kind.usesTopics {
                    topicsSection(goal, now: now)
                }
                milestonesSection(goal)
                notesSection(goal)
                if goal.kind == .fitness {
                    NavigationLink(value: GoalRoute.workout) {
                        AnchorRow(systemImage: "dumbbell", title: "Workout", detail: "Log today's sets") {
                            AnchorDisclosure()
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("goal.workout")
                }
                settingsSection(goal)
            }
            .padding(.horizontal, AnchorSpacing.xl)
            .padding(.top, AnchorSpacing.sm)
            .padding(.bottom, AnchorSpacing.xl)
        }
        .anchorScreen()
        .navigationTitle(goal.title)
        .anchorHeaderOwnsTitle()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editing = GoalEditorView.draft(for: goal) }
                    .accessibilityIdentifier("goal.edit")
            }
        }
        .sheet(item: $editing) { draft in
            GoalEditorView(draft: draft, goal: goal)
        }
        .sheet(item: $plan) { plan in
            GoalWeekPlanSheet(plan: plan, topicTitles: store.goalTopicTitles()) {
                accept(plan, goal: goal)
            }
        }
        .confirmationDialog("Delete \(goal.title)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete goal", role: .destructive) {
                store.deleteGoal(goal)
                dismiss()
            }
        } message: {
            Text("Its topics, milestones and sessions that haven't started are removed. Past sessions stay in your history.")
        }
    }

    // MARK: - This week

    private func weekSection(_ goal: Goal, progress: GoalWeekProgress) -> some View {
        let calendar = store.clock.calendar
        return VStack(alignment: .leading, spacing: AnchorSpacing.md) {
            AnchorMetricStrip {
                AnchorMetric(label: "This week", value: "\(progress.completedSessions)/\(progress.target.sessions)", context: "sessions done")
                AnchorMetric(label: "Time", value: TodayFormat.duration(minutes: progress.completedMinutes), context: "spent this week")
            }
            AnchorProgressLine(value: Double(progress.completedSessions) / Double(max(progress.target.sessions, 1)))
            if store.isRestingFitnessGoal(goal) && !goal.isArchived {
                Text("Paused while every gym day is Rest. It comes back when you add a gym day in Settings › Gym schedule.")
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if goal.isArchived {
                Text("Paused. Resume it to plan sessions again.")
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
            } else if let target = goal.targetDate, calendar.startOfDay(for: target) < calendar.startOfDay(for: store.clock.now) {
                Text("The target date has passed. Edit the goal to set a new one.")
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
            } else if progress.sessionsToPlan > 0 {
                Button("Plan this week") {
                    plan = GoalCoordinator(store: store).weekPlan(goalIDs: [goal.id], now: store.clock.now)
                }
                .buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
                .accessibilityHint("Shows suggested sessions before anything is added")
                .accessibilityIdentifier("goal.planWeek")
            } else {
                Text("This week's sessions are planned.")
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
        }
    }

    @ViewBuilder
    private var feedback: some View {
        if let token = undoCoordinator.token, case .goalSessions = token.kind {
            AnchorNotice(systemImage: "arrow.uturn.backward", message: token.message, tone: .accent, actionTitle: "Undo") {
                undoCoordinator.undo(using: store)
            }
            .accessibilityIdentifier("goal.undo")
        } else if let notice {
            AnchorNotice(systemImage: "info.circle", message: notice)
        }
    }

    private func accept(_ plan: GoalWeekPlan, goal: Goal) {
        do {
            let created = try GoalCoordinator(store: store).apply(plan)
            let count = created.count
            undoCoordinator.register(UndoToken(
                message: count == 1 ? "Added 1 session" : "Added \(count) sessions",
                kind: .goalSessions(created)
            ))
            notice = nil
            Haptics.light()
        } catch {
            notice = "Couldn't add the sessions. Nothing was changed."
        }
    }

    // MARK: - Coming up

    @ViewBuilder
    private func upcomingSection(_ goal: Goal, now: Date) -> some View {
        let titles = store.goalTopicTitles()
        let week = GoalWeek.interval(containing: now, calendar: store.clock.calendar)
        let upcoming = store.goalBlocks(goalID: goal.id).filter { $0.endAt > now && $0.startAt < week.end }
        if !upcoming.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Coming up")
                ForEach(Array(upcoming.enumerated()), id: \.element.id) { index, block in
                    if index > 0 { AnchorHairline() }
                    AnchorRow(
                        title: GoalFormat.session(block.startAt),
                        detail: [
                            block.goalSessionKind?.displayName,
                            block.goalTopicID.flatMap { titles[$0] },
                        ].compactMap { $0 }.joined(separator: " · ")
                    )
                }
            }
        }
    }

    // MARK: - Topics (P4-E)

    private func topicsSection(_ goal: Goal, now: Date) -> some View {
        let calendar = store.clock.calendar
        let snapshots = store.topicSnapshots(goalID: goal.id)
        let records = Dictionary(store.fetchTopics(goalID: goal.id).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "Topics")
            ForEach(Array(snapshots.enumerated()), id: \.element.id) { index, topic in
                if index > 0 { AnchorHairline() }
                AnchorRow(title: topic.title, detail: topicDetail(topic, now: now, calendar: calendar)) {
                    if let record = records[topic.id] {
                        Menu {
                            Button(topic.isConfident ? "Not confident yet" : "Mark confident") {
                                store.setTopicConfident(record, !topic.isConfident)
                            }
                            Button("Remove topic", role: .destructive) { store.deleteTopic(record) }
                        } label: {
                            Image(systemName: "ellipsis")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Options for \(topic.title)")
                    }
                }
                .accessibilityIdentifier("goal.topic.\(topic.title)")
            }
            addField("New topic", text: $newTopic, identifier: "goal.addTopic") {
                _ = try? store.addTopic(to: goal, title: newTopic)
                newTopic = ""
            }
        }
    }

    private func topicDetail(_ topic: GoalTopicSnapshot, now: Date, calendar: Calendar) -> String {
        let state = RevisionSchedule.state(of: topic, now: now, calendar: calendar)
        switch state {
        case .learning:
            if let due = RevisionSchedule.dueDate(for: topic, calendar: calendar) {
                return "Learning · revise " + due.formatted(.dateTime.weekday(.wide))
            }
            return state.displayName
        case .revise:
            return "Due for revision"
        case .notStarted, .confident:
            return state.displayName
        }
    }

    // MARK: - Milestones

    private func milestonesSection(_ goal: Goal) -> some View {
        let items = store.fetchMilestones(goalID: goal.id)
        return VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "Milestones")
            ForEach(Array(items.enumerated()), id: \.element.id) { index, milestone in
                if index > 0 { AnchorHairline() }
                AnchorCheckRow(
                    title: milestone.title,
                    detail: milestone.targetDate.map { "By " + $0.formatted(date: .abbreviated, time: .omitted) },
                    isDone: milestone.completedAt != nil,
                    detailIsAttention: false
                ) {
                    store.setMilestoneDone(milestone, milestone.completedAt == nil)
                }
                .contextMenu {
                    Button("Remove milestone", role: .destructive) { store.deleteMilestone(milestone) }
                }
            }
            addField("New milestone", text: $newMilestone, identifier: "goal.addMilestone") {
                _ = try? store.addMilestone(to: goal, title: newMilestone)
                newMilestone = ""
            }
        }
    }

    // MARK: - Notes

    @ViewBuilder
    private func notesSection(_ goal: Goal) -> some View {
        let notes = store.sessionNotes(goalID: goal.id)
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Notes")
                ForEach(Array(notes.prefix(5).enumerated()), id: \.offset) { index, item in
                    if index > 0 { AnchorHairline() }
                    AnchorRow(
                        title: item.note,
                        detail: [item.kind?.displayName, item.date.formatted(date: .abbreviated, time: .omitted)]
                            .compactMap { $0 }.joined(separator: " · ")
                    )
                }
            }
        }
    }

    // MARK: - Settings

    private func settingsSection(_ goal: Goal) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            AnchorSectionHeader(title: "Goal")
            Toggle("Suggest sessions in Today", isOn: Binding(
                get: { goal.todayOffersEnabled },
                set: { store.setGoalTodayOffers(goal, $0) }
            ))
            .font(AnchorFont.body)
            .frame(minHeight: 44)
            HStack(spacing: AnchorSpacing.md) {
                Button(goal.isArchived ? "Resume goal" : "Pause goal") {
                    store.setGoalArchived(goal, !goal.isArchived)
                }
                .buttonStyle(.anchorSecondary)
                Button("Delete", role: .destructive) { confirmDelete = true }
                    .buttonStyle(AnchorButtonStyle(kind: .quiet, tint: AnchorColor.danger))
            }
        }
    }

    private func addField(_ placeholder: String, text: Binding<String>, identifier: String, add: @escaping () -> Void) -> some View {
        HStack(spacing: AnchorSpacing.sm) {
            TextField(placeholder, text: text)
                .font(AnchorFont.body)
                .submitLabel(.done)
                .onSubmit { if !text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty { add() } }
                .accessibilityIdentifier(identifier)
            Button("Add", action: add)
                .buttonStyle(.anchorQuiet)
                .disabled(text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .frame(minHeight: 44)
        .padding(.top, AnchorSpacing.xs)
    }
}

extension GoalWeekPlan: Identifiable {
    var id: [UUID] { sessions.map(\.id) }
}
