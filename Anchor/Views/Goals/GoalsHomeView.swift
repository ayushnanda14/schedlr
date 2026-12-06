import SwiftUI
import SwiftData

/// The Goals tab (PLAN-006, P4-G): your goals with this week's progress, each opening its
/// detail. Adding a goal starts from the interview-preparation preset or a blank goal.
struct GoalsHomeView: View {
    @Environment(LocalSwiftDataStore.self) private var store
    // Observed so the list refreshes when goals, sessions or completions change.
    @Query private var goals: [Goal]
    @Query private var blocks: [TimeBlock]
    @Query private var events: [ActivityCompletionEvent]
    @State private var newGoal: GoalDraft?

    var body: some View {
        let live = store.fetchGoals(includeArchived: true)
        let active = live.filter { !store.isPaused($0) }
        let paused = live.filter { store.isPaused($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.section) {
                AnchorPageHeader(
                    title: "Goals",
                    detail: "Set a weekly target. Anchor suggests when; nothing is added until you say so."
                )
                if active.isEmpty && paused.isEmpty {
                    AnchorEmptyState(
                        systemImage: "target",
                        title: "No goals yet",
                        message: "Add a goal and a weekly target, and Anchor will suggest free time for it.",
                        actionTitle: "Add a goal"
                    ) {
                        newGoal = .interviewPreparation()
                    }
                    .accessibilityIdentifier("goals.empty")
                } else {
                    if !active.isEmpty {
                        goalList(active, title: "This week")
                    }
                    if !paused.isEmpty {
                        goalList(paused, title: "Paused")
                    }
                }
            }
            .padding(.horizontal, AnchorSpacing.xl)
            .padding(.top, AnchorSpacing.sm)
            .padding(.bottom, AnchorSpacing.xl)
        }
        .anchorScreen()
        .navigationTitle("Goals")
        .anchorHeaderOwnsTitle()
        .navigationBarTitleDisplayMode(.inline)
        .anchorTabRoot()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Interview preparation") { newGoal = .interviewPreparation() }
                    Button("Blank goal") {
                        newGoal = GoalDraft(title: "", kind: .learning, weeklySessions: 3, sessionMinutes: 45)
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add goal")
                .accessibilityIdentifier("goals.add")
            }
        }
        .sheet(item: $newGoal) { draft in
            GoalEditorView(draft: draft, goal: nil)
        }
        .navigationDestination(for: GoalRoute.self) { route in
            switch route {
            case .goal(let id): GoalDetailView(goalID: id)
            case .workout: WorkoutView()
            }
        }
        .accessibilityIdentifier("goals.root")
    }

    private func goalList(_ goals: [Goal], title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: title)
            ForEach(Array(goals.enumerated()), id: \.element.id) { index, goal in
                if index > 0 { AnchorHairline() }
                NavigationLink(value: GoalRoute.goal(goal.id)) {
                    goalRow(goal)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("goals.row.\(goal.title)")
            }
        }
    }

    private func goalRow(_ goal: Goal) -> some View {
        let progress = store.weekProgress(for: goal, now: store.clock.now)
        let fraction = Double(progress.completedSessions) / Double(max(progress.target.sessions, 1))
        return VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
            AnchorRow(
                systemImage: GoalFormat.systemImage(goal.kind),
                title: goal.title,
                detail: store.isRestingFitnessGoal(goal)
                    ? "Paused while every gym day is Rest"
                    : goal.isArchived ? "Paused" : GoalFormat.week(progress),
                isDimmed: store.isPaused(goal)
            ) {
                AnchorDisclosure()
            }
            if !store.isPaused(goal) {
                AnchorProgressLine(value: fraction)
                    .padding(.leading, 24 + AnchorSpacing.md)
                    .padding(.bottom, AnchorSpacing.sm)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Screens pushed under the Goals tab.
enum GoalRoute: Hashable {
    case goal(UUID)
    case workout
}

extension GoalDraft: Identifiable {
    /// A draft is presented once at a time; a fresh identity each time it is set is enough.
    var id: String { "\(title)|\(kind.rawValue)|\(weeklySessions)|\(sessionMinutes)" }
}

#Preview {
    NavigationStack { GoalsHomeView() }
        .anchorPreview()
}
