import SwiftUI
import SwiftData

/// The Plan tab's root: the routines and house tasks the user plans around. Each row opens
/// the existing screen for it (PLAN-004 navigation map). Glance here, detail one tap away.
struct PlanHomeView: View {
    @Query(filter: #Predicate<GymScheduleDay> { $0.isDeleted == false }) private var gymSchedule: [GymScheduleDay]
    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]

    private var todaySplit: SplitDay { GymDay.split(schedule: gymSchedule) }

    private var workoutDetail: String {
        // At home there's no split to follow (PLAN-019 P19-D).
        if profiles.first?.trainingPlace == .home { return "Log today's workout" }
        return todaySplit == .rest ? "Rest day today" : "Today: \(todaySplit.displayName)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.xl) {
                VStack(alignment: .leading, spacing: 0) {
                    AnchorSectionHeader(title: "Routines")
                    planRow(.workout, systemImage: "dumbbell", title: "Workout", detail: workoutDetail)
                        .accessibilityIdentifier(AnchorAID.planWorkout)
                    AnchorHairline()
                    planRow(.nutrition, systemImage: "fork.knife", title: "Nutrition", detail: "Targets and weight")
                    AnchorHairline()
                    planRow(.skincare, systemImage: "drop", title: "Skincare", detail: "Morning and evening")
                }
                VStack(alignment: .leading, spacing: 0) {
                    AnchorSectionHeader(title: "Home")
                    planRow(.houseTasks, systemImage: "house", title: "House tasks", detail: "Recurring chores")
                }
            }
            .padding(.horizontal, AnchorSpacing.xl)
            .padding(.vertical, AnchorSpacing.md)
        }
        .anchorScreen()
        .navigationTitle("Plan")
        .anchorTabRoot()
    }

    private func planRow(_ route: PlanRoute, systemImage: String, title: String, detail: String) -> some View {
        NavigationLink(value: route) {
            AnchorRow(systemImage: systemImage, title: title, detail: detail) {
                AnchorDisclosure()
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack { PlanHomeView() }
        .anchorPreview()
}
