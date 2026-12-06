import SwiftUI
import SwiftData

/// Goals in the Progress tab (PLAN-006 step 7, P4-G): each goal's week, time spent and topics
/// covered. Done sessions only; nothing counts what wasn't done (P4-D).
struct GoalsProgressSection: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Query private var goals: [Goal]
    @Query private var events: [ActivityCompletionEvent]

    var body: some View {
        let live = store.fetchGoals().filter { !store.isRestingFitnessGoal($0) }
        if !live.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Goals")
                ForEach(Array(live.enumerated()), id: \.element.id) { index, goal in
                    if index > 0 { AnchorHairline() }
                    row(goal)
                }
            }
            .accessibilityIdentifier("progress.goals")
        }
    }

    private func row(_ goal: Goal) -> some View {
        let now = store.clock.now
        let progress = store.weekProgress(for: goal, now: now)
        var detail = [
            GoalFormat.week(progress),
            TodayFormat.duration(minutes: progress.completedMinutes),
        ]
        if goal.kind.usesTopics {
            let topics = store.topicSnapshots(goalID: goal.id)
            let covered = topics.filter { $0.studyCount > 0 || $0.isConfident }.count
            if !topics.isEmpty { detail.append("\(covered) of \(topics.count) topics covered") }
        }
        return VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
            AnchorRow(systemImage: GoalFormat.systemImage(goal.kind), title: goal.title, detail: detail.joined(separator: " · "))
            AnchorProgressLine(value: Double(progress.completedSessions) / Double(max(progress.target.sessions, 1)))
                .padding(.leading, 24 + AnchorSpacing.md)
                .padding(.bottom, AnchorSpacing.sm)
        }
        .accessibilityElement(children: .combine)
    }
}
