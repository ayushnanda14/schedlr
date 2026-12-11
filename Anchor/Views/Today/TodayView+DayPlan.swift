import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Suggested day (PLAN-019 task 7, gallery 7 and 8)

    /// The card's state at `now`; the rows come from the last refresh, so they don't move each minute.
    func dayCard(at now: Date) -> SuggestedDayCard? {
        DayPlanCoordinator(store: store).card(now: now, dismissedDay: dismissedDayPlan)
    }

    /// The suggestion while its card shows; the goal offer gives way to it (its sessions are in it).
    func shownDayProposal(at now: Date) -> DayProposal? {
        guard dayCard(at: now) == .proposal, let dayProposal, !(dayProposal.rows.isEmpty && dayProposal.didntFit.isEmpty) else { return nil }
        return dayProposal
    }

    func refreshDayPlan() {
        dayProposal = DayPlanCoordinator(store: store).proposal(now: store.clock.now, excludingGoals: dismissedGoalIDsToday)
    }

    /// Each minute: once a row's start is more than a few minutes past, suggest again from now.
    func refreshAgedDayPlan(at now: Date) {
        let earliest = now.addingTimeInterval(TimeInterval(-DayProposer.pastToleranceMinutes * 60))
        if dayProposal?.rows.contains(where: { $0.startAt < earliest }) == true { refreshDayPlan() }
    }

    @ViewBuilder
    func dayPlanCard(now: Date) -> some View {
        if dayCard(at: now) == .setUp {
            dayCardContainer {
                AnchorEmptyState(
                    systemImage: "calendar",
                    title: "Your day, suggested",
                    message: "Tell Anchor how your days usually go, and it suggests a plan each morning.",
                    actionTitle: "Set up my usual day"
                ) { showUsualDay = true }
                Button("Not now") { dismissDayPlan() }
                    .buttonStyle(.anchorQuiet)
                    .accessibilityLabel("Not now. Hides this until tomorrow")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("today.dayPlan.setUp")
        } else if let proposal = shownDayProposal(at: now) {
            dayCardContainer {
                Text("Your day, suggested")
                    .font(AnchorFont.heading)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(proposal.rows) { row in
                        DayPlanRow(time: row.startAt, title: row.title, detail: detail(row), end: row.endAt)
                    }
                    if let windDown = proposal.windDown {
                        DayPlanRow(time: windDown, title: "Wind down", detail: nil, end: nil)
                    }
                }
                if !proposal.didntFit.isEmpty {
                    Text("No room today for \(proposal.didntFit.formatted(.list(type: .and))).")
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AnchorSpacing.sm) { dayPlanActions(proposal) }
                    VStack(alignment: .leading, spacing: AnchorSpacing.sm) { dayPlanActions(proposal) }
                }
                if !proposal.rows.isEmpty {
                    Text("Each block gets a reminder.")
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("today.dayPlan")
        }
    }

    @ViewBuilder
    private func dayPlanActions(_ proposal: DayProposal) -> some View {
        // Nothing fitted: only the "No room today" line and Not today.
        if !proposal.rows.isEmpty {
            Button("Accept") { _ = acceptDay(proposal.rows, fromEdit: false) }
                .buttonStyle(.anchorPrimary)
                .accessibilityLabel("Accept your suggested day")
                .accessibilityIdentifier("today.dayPlan.accept")
            Button("Edit") { editingDay = proposal }
                .buttonStyle(.anchorSecondary)
                .accessibilityLabel("Edit your suggested day")
        }
        Button("Not today") { dismissDayPlan() }
            .buttonStyle(.anchorQuiet)
            .accessibilityLabel("Not today. Hides the suggestion until tomorrow")
    }

    private func dayCardContainer(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.md) { content() }
            .padding(AnchorSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AnchorColor.surface, in: RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous).strokeBorder(AnchorColor.border))
    }

    /// Length for the workout and goal sessions; a goal session's topic too.
    private func detail(_ row: ProposedDayRow) -> String? {
        let minutes = TodayFormat.duration(minutes: Int(row.endAt.timeIntervalSince(row.startAt) / 60))
        switch row.role {
        case .work, .meal: return nil
        case .workout: return minutes
        case .goal(let session):
            return [session.topicID.flatMap { store.goalTopicTitles()[$0] }, minutes].compactMap { $0 }.joined(separator: " · ")
        }
    }

    /// Adds the rows as today's blocks with one Undo. From the edit sheet, returns why nothing was
    /// added, shown there; from the card, says the day changed and suggests it again.
    func acceptDay(_ rows: [ProposedDayRow], fromEdit: Bool) -> String? {
        do {
            let created = try DayPlanCoordinator(store: store).accept(rows, now: store.clock.now)
            undoCoordinator.register(UndoToken(
                message: "Added \(created.count) \(created.count == 1 ? "block" : "blocks") to today",
                kind: .suggestedDay(created)
            ))
            captureNotice = nil
            editingDay = nil
            Haptics.light()
        } catch DayPlanCoordinator.AcceptError.refused(let message) where fromEdit {
            return message
        } catch {
            editingDay = nil
            captureNotice = "Your day changed, so nothing was added. Check the new suggestion."
        }
        refreshProposal()
        return nil
    }

    func dismissDayPlan() {
        dismissedDayPlan = MorningSectionRule.dayKey(store.clock.now, calendar: store.clock.calendar)
        refreshGoalOffer()
        // The morning briefing's "Your day is ready" line goes too.
        refreshNotifications()
    }

    // MARK: - Still working (gallery 8)

    /// Today's last accepted Work, just past its planned end and not marked done, as Now's item,
    /// unless something other than a suggested block is current.
    func overrunWorkItem(at now: Date, current: TodayTimelineItem?) -> TodayTimelineItem? {
        guard let block = DayPlanCoordinator(store: store).overrunWork(now: now, currentBlockID: current?.timeBlockID ?? current?.id) else { return nil }
        return TodayTimelineItem(
            id: block.id,
            title: "Work",
            detail: "",
            startAt: block.startAt,
            endAt: block.endAt,
            kind: .fixedCommitment,
            isLocked: block.isLocked,
            timeBlockID: block.id,
            activityID: block.activityID
        )
    }

    /// "Still working" adds 30 minutes through the usual Now action, so the replan proposal moves
    /// what comes next (PLAN-005); Done marks Work done.
    func overrunCard(_ item: TodayTimelineItem, now: Date) -> some View {
        let over = max(Int(now.timeIntervalSince(item.endAt ?? now) / 60), 0)
        let range = item.startAt.flatMap { start in item.endAt.map { (start..<$0).formatted(.interval.hour().minute()) } }
        return AnchorNowCard(
            title: item.title,
            timeRange: [range, over > 0 ? "\(TodayFormat.duration(minutes: over)) over" : nil].compactMap { $0 }.joined(separator: " · "),
            progress: 1
        ) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AnchorSpacing.sm) { overrunActions(item) }
                VStack(alignment: .leading, spacing: AnchorSpacing.sm) { overrunActions(item) }
            }
        }
    }

    @ViewBuilder
    private func overrunActions(_ item: TodayTimelineItem) -> some View {
        Button("Still working") { Haptics.light(); extend(item, by: 30, fromNow: true) }
            .buttonStyle(.anchorPrimary)
            .accessibilityHint("Work runs 30 more minutes from now")
            .accessibilityIdentifier("today.stillWorking")
        Button("Done") { completeTimelineItem(item) }
            .buttonStyle(.anchorSecondary)
            .accessibilityLabel("Mark Work done")
    }
}

/// One row of the suggested day. The time column has a fixed width so "10:00 AM" and
/// "9:00 AM" rows line up; VoiceOver reads "10:00 AM, Work, until 1:30 PM".
private struct DayPlanRow: View {
    var time: Date
    var title: String
    var detail: String?
    var end: Date?

    var body: some View {
        // Wrapped, so this element replaces the row's own (time, title, detail, "Later").
        HStack { AnchorTimeBlockRow(time: Self.text(time), title: title, detail: detail, state: .upcoming) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([Self.text(time), title, end.map { "until \(Self.text($0))" }].compactMap { $0 }.joined(separator: ", "))
    }

    private static func text(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}

/// Edit: include each row or not, and move its start; lengths stay (gallery 7, Edit). Save is
/// Accept with the edits; an overlap is refused here.
struct DayPlanEditSheet: View {
    let proposal: DayProposal
    let occupied: [DateInterval]
    let window: DateInterval
    let now: Date
    /// Returns why nothing was added, shown inline.
    let onSave: ([ProposedDayRow]) -> String?
    let onCancel: () -> Void

    @State private var included: Set<String>
    @State private var starts: [String: Date]
    @State private var refusal: String?

    init(proposal: DayProposal, occupied: [DateInterval], window: DateInterval, now: Date,
         onSave: @escaping ([ProposedDayRow]) -> String?, onCancel: @escaping () -> Void) {
        self.proposal = proposal
        self.occupied = occupied
        self.window = window
        self.now = now
        self.onSave = onSave
        self.onCancel = onCancel
        _included = State(initialValue: Set(proposal.rows.map(\.id)))
        _starts = State(initialValue: Dictionary(uniqueKeysWithValues: proposal.rows.map { ($0.id, $0.startAt) }))
    }

    private var edited: [ProposedDayRow] {
        proposal.rows.filter { included.contains($0.id) }.map { row in
            var moved = row
            let start = starts[row.id] ?? row.startAt
            moved.endAt = start.addingTimeInterval(row.endAt.timeIntervalSince(row.startAt))
            moved.startAt = start
            if case .goal(var session) = row.role {
                session.startAt = moved.startAt
                session.endAt = moved.endAt
                moved.role = .goal(session)
            }
            return moved
        }
    }

    private var overlap: String? { refusal ?? DayProposer.refusal(of: edited, now: now, window: window, occupied: occupied) }

    var body: some View {
        NavigationStack {
            AnchorForm {
                AnchorFormSection(footer: overlap) {
                    ForEach(proposal.rows) { row in
                        VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                            Toggle(row.title, isOn: Binding(
                                get: { included.contains(row.id) },
                                set: { isOn in
                                    refusal = nil
                                    if isOn { included.insert(row.id) } else { included.remove(row.id) }
                                }
                            ))
                            if included.contains(row.id) {
                                DatePicker("Start", selection: Binding(
                                    get: { starts[row.id] ?? row.startAt },
                                    set: { refusal = nil; starts[row.id] = $0 }
                                ), displayedComponents: .hourAndMinute)
                                .accessibilityLabel("\(row.title) start")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Your day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { refusal = onSave(edited) }
                        .disabled(edited.isEmpty || overlap != nil)
                        .accessibilityIdentifier("dayPlan.edit.save")
                }
            }
        }
    }
}
