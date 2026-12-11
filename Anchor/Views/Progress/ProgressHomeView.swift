import SwiftUI
import SwiftData

/// The Progress tab's root: history (with workout progression) at a glance, with Insights a
/// tap away (PLAN-004 navigation map).
struct ProgressHomeView: View {
    var body: some View {
        HistoryView(title: "Progress", showsGoals: true)
            .anchorTabRoot()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        InsightsView()
                    } label: {
                        Text("Insights")
                    }
                    .accessibilityHint("Learned assumptions and experiments")
                    .accessibilityIdentifier("progress.insights")
                }
            }
    }
}

/// Walks this week in the Progress tab (PLAN-016), shaped like a goal's week. Shown while walk
/// nudges are on.
struct WalksProgressSection: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Query(filter: #Predicate<NotificationPreferences> { $0.isDeleted == false }) private var preferences: [NotificationPreferences]
    /// Observed so the count follows new answers; read through `WalkRepository`.
    @Query(filter: #Predicate<WalkDay> { $0.isDeleted == false }) private var walkDays: [WalkDay]

    var body: some View {
        if preferences.first?.walkEnabled == true {
            let walked = store.walksDone(inWeekOf: store.clock.now)
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Walks")
                VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                    AnchorRow(systemImage: "figure.walk", title: "Walks", detail: "\(walked) of 7 days this week")
                    AnchorProgressLine(value: Double(walked) / 7)
                        .padding(.leading, 24 + AnchorSpacing.md)
                        .padding(.bottom, AnchorSpacing.sm)
                }
                .accessibilityElement(children: .combine)
            }
            .accessibilityIdentifier("progress.walks")
        }
    }
}

#Preview {
    NavigationStack { ProgressHomeView() }
        .anchorPreview()
}
