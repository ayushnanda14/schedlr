import SwiftUI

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

#Preview {
    NavigationStack { ProgressHomeView() }
        .anchorPreview()
}
