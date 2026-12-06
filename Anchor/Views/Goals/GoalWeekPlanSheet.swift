import SwiftUI

/// The preview for "Plan this week" (P4-C): the sessions Anchor suggests, and anything that
/// doesn't fit. Nothing is added until you tap Add.
struct GoalWeekPlanSheet: View {
    @Environment(\.dismiss) private var dismiss
    let plan: GoalWeekPlan
    let topicTitles: [UUID: String]
    let onAccept: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
                    if plan.sessions.isEmpty {
                        AnchorEmptyState(
                            systemImage: "calendar.badge.exclamationmark",
                            title: "No free time left this week",
                            message: "Everything up to Sunday is taken. Next week starts fresh."
                        )
                    } else {
                        Text("These fit around what you already have. Each one can still be moved or removed in Today.")
                            .font(AnchorFont.subheadline)
                            .foregroundStyle(AnchorColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(plan.sessions.enumerated()), id: \.element.id) { index, session in
                                if index > 0 { AnchorHairline() }
                                AnchorRow(
                                    systemImage: "calendar",
                                    title: GoalFormat.session(session.startAt),
                                    detail: detail(session)
                                )
                            }
                        }
                    }
                    let unfit = plan.unfit.values.reduce(0, +)
                    if unfit > 0 {
                        AnchorNotice(
                            systemImage: "info.circle",
                            message: unfit == 1
                                ? "One session doesn't fit this week. That's fine; next week starts fresh."
                                : "\(unfit) sessions don't fit this week. That's fine; next week starts fresh."
                        )
                    }
                }
                .padding(.horizontal, AnchorSpacing.lg)
                .padding(.vertical, AnchorSpacing.md)
            }
            .anchorScreen()
            .navigationTitle("Plan this week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if !plan.sessions.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(plan.sessions.count == 1 ? "Add 1" : "Add \(plan.sessions.count)") {
                            onAccept()
                            dismiss()
                        }
                        .accessibilityIdentifier("goalPlan.accept")
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func detail(_ session: ProposedGoalSession) -> String {
        let parts = [
            TodayFormat.duration(minutes: Int(session.endAt.timeIntervalSince(session.startAt) / 60)),
            session.kind.displayName,
            session.topicID.flatMap { topicTitles[$0] },
        ]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }
}
