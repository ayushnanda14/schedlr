import SwiftUI

/// Create or edit a goal (PLAN-006 step 5): title, kind, weekly target, preferred time, days,
/// an optional target date, and for a new interview-preparation goal its starting topics.
struct GoalEditorView: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: GoalDraft
    @State private var hasTargetDate: Bool
    @State private var useStartTime: Bool
    @State private var errorMessage: String?
    let goal: Goal?

    init(draft: GoalDraft, goal: Goal?) {
        self.goal = goal
        _draft = State(initialValue: draft)
        _hasTargetDate = State(initialValue: draft.targetDate != nil)
        _useStartTime = State(initialValue: draft.preferredStartMinute != nil)
    }

    /// The draft for editing an existing goal.
    static func draft(for goal: Goal) -> GoalDraft {
        GoalDraft(
            title: goal.title,
            kind: goal.kind,
            weeklySessions: goal.weeklySessions,
            sessionMinutes: goal.sessionMinutes,
            preferredTime: goal.preferredTime,
            preferredStartMinute: goal.preferredStartMinute,
            fixedWeekdays: goal.fixedWeekdays,
            targetDate: goal.targetDate,
            notes: goal.notes
        )
    }

    private var isFitnessFromGym: Bool { goal?.seedKey == LocalSwiftDataStore.fitnessSeedKey }

    var body: some View {
        NavigationStack {
            AnchorForm {
                AnchorFormSection("Goal") {
                    TextField("Title", text: $draft.title)
                        .accessibilityIdentifier("goalEditor.title")
                    if !isFitnessFromGym {
                        Picker("Kind", selection: $draft.kind) {
                            ForEach(GoalKind.allCases) { Text($0.displayName).tag($0) }
                        }
                    }
                }
                AnchorFormSection(
                    "Each week",
                    footer: "Anchor suggests free time for these sessions around your day. You choose what goes in."
                ) {
                    if isFitnessFromGym {
                        LabeledContent("Sessions", value: "\(draft.weeklySessions), one per gym day")
                    } else {
                        Stepper(
                            "Sessions: \(draft.weeklySessions)",
                            value: $draft.weeklySessions,
                            in: GoalDraft.sessionRange
                        )
                        .accessibilityIdentifier("goalEditor.sessions")
                    }
                    Stepper(
                        "Each: \(TodayFormat.duration(minutes: draft.sessionMinutes))",
                        value: $draft.sessionMinutes,
                        in: GoalDraft.minutesRange,
                        step: 5
                    )
                    Picker("Best time", selection: $draft.preferredTime) {
                        ForEach(GoalPreferredTime.allCases) { Text($0.displayName).tag($0) }
                    }
                    Toggle("Set a start time", isOn: $useStartTime.animation())
                    if useStartTime {
                        DatePicker("Starts at", selection: startTimeBinding, displayedComponents: .hourAndMinute)
                    }
                }
                AnchorFormSection(
                    "Days",
                    footer: isFitnessFromGym
                        ? "Your gym days, from Settings › Gym schedule."
                        : "No days chosen means any day."
                ) {
                    if isFitnessFromGym {
                        Text(GoalFormat.weekdays(draft.fixedWeekdays, calendar: store.clock.calendar))
                    } else {
                        weekdayChips
                    }
                }
                AnchorFormSection("Target date") {
                    Toggle("Has a target date", isOn: $hasTargetDate.animation())
                    if hasTargetDate {
                        DatePicker("Date", selection: targetDateBinding, displayedComponents: .date)
                    }
                }
                if goal == nil && draft.kind.usesTopics {
                    AnchorFormSection("Topics", footer: "You can edit, add or remove topics later.") {
                        // Bound through a guarded binding: a stale index after a delete reads ""
                        // instead of crashing (PLAN-006 review).
                        ForEach(draft.topicTitles.indices, id: \.self) { index in
                            TextField("Topic", text: topicBinding(index))
                        }
                        .onDelete { draft.topicTitles.remove(atOffsets: $0) }
                        Button("Add topic") { draft.topicTitles.append("") }
                    }
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.attention)
                }
            }
            .navigationTitle(goal == nil ? "New goal" : "Edit goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("goalEditor.save")
                }
            }
        }
        .presentationDetents([.large])
    }

    private var weekdayChips: some View {
        let calendar = store.clock.calendar
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: AnchorSpacing.xs) { chips(order, calendar: calendar) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], alignment: .leading, spacing: AnchorSpacing.xs) {
                chips(order, calendar: calendar)
            }
        }
    }

    @ViewBuilder
    private func chips(_ order: [Int], calendar: Calendar) -> some View {
        ForEach(order, id: \.self) { weekday in
            let selected = draft.fixedWeekdays.contains(weekday)
            Button {
                if selected {
                    draft.fixedWeekdays.removeAll { $0 == weekday }
                } else {
                    draft.fixedWeekdays.append(weekday)
                }
            } label: {
                Text(calendar.shortWeekdaySymbols[weekday - 1])
                    .font(AnchorFont.captionEmphasized)
                    .padding(.horizontal, 10)
                    .frame(minWidth: 44, minHeight: 44)
                    .anchorChoiceChip(selected: selected)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(calendar.weekdaySymbols[weekday - 1])
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private func topicBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { draft.topicTitles.indices.contains(index) ? draft.topicTitles[index] : "" },
            set: { if draft.topicTitles.indices.contains(index) { draft.topicTitles[index] = $0 } }
        )
    }

    private var targetDateBinding: Binding<Date> {
        Binding(
            get: { draft.targetDate ?? store.clock.calendar.date(byAdding: .month, value: 1, to: store.clock.now) ?? store.clock.now },
            set: { draft.targetDate = $0 }
        )
    }

    private var startTimeBinding: Binding<Date> {
        let calendar = store.clock.calendar
        return Binding(
            get: {
                let minute = draft.preferredStartMinute ?? 7 * 60
                return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: store.clock.now) ?? store.clock.now
            },
            set: {
                draft.preferredStartMinute = calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0)
            }
        )
    }

    private func save() {
        var final = draft
        if !hasTargetDate { final.targetDate = nil } else if final.targetDate == nil { final.targetDate = targetDateBinding.wrappedValue }
        if !useStartTime { final.preferredStartMinute = nil } else if final.preferredStartMinute == nil { final.preferredStartMinute = 7 * 60 }
        do {
            if let goal {
                try store.updateGoal(goal, with: final)
            } else {
                try store.createGoal(final)
            }
            dismiss()
        } catch GoalRepositoryError.emptyTitle {
            errorMessage = "Give the goal a title."
        } catch {
            errorMessage = "Sessions must be 1–14 a week, each 10 min to 4 h."
        }
    }
}
