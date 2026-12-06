import SwiftUI
import SwiftData

struct TasksView: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(UndoCoordinator.self) private var undoCoordinator
    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]
    @Query(
        filter: #Predicate<PeriodicTask> { $0.isDeleted == false },
        sort: \PeriodicTask.title
    ) private var periodicTasks: [PeriodicTask]

    private var profile: UserProfile? { profiles.first }

    private var visibleTasks: [PeriodicTask] {
        guard let profile, profile.currentMode != .away else { return [] }
        return periodicTasks
            .filter { $0.activeInModes.contains(profile.currentMode) }
            .sorted { lhs, rhs in
                if lhs.isOverdue != rhs.isOverdue { return lhs.isOverdue && !rhs.isOverdue }
                let leftDue = lhs.nextDueDate ?? .distantPast
                let rightDue = rhs.nextDueDate ?? .distantPast
                return leftDue < rightDue
            }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AnchorSpacing.section) {
                AnchorPageHeader(eyebrow: "Home", title: "House tasks", detail: headerDetail)
                if let token = undoCoordinator.token {
                    UndoBanner(message: token.message) {
                        undoCoordinator.undo(using: store)
                    }
                }
                if profile?.currentMode == .away {
                    AnchorEmptyState(
                        systemImage: "airplane",
                        title: "Paused while you're away",
                        message: "House tasks come back when you switch out of Away mode."
                    )
                } else if visibleTasks.isEmpty {
                    AnchorEmptyState(
                        systemImage: "house",
                        title: "No tasks for this mode",
                        message: "Recurring house tasks show up in Living Alone mode."
                    )
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(visibleTasks, id: \.persistentModelID) { task in
                            PeriodicTaskRow(task: task, showsDueDate: true) {
                                markDone(task)
                            }
                            AnchorHairline()
                        }
                    }
                }
            }
            .padding(.horizontal, AnchorSpacing.xl)
            .padding(.top, AnchorSpacing.sm)
            .padding(.bottom, AnchorSpacing.xl)
        }
        .background(AnchorScreenBackground())
        .navigationTitle("House tasks")
        .anchorHeaderOwnsTitle()
        .anchorTabRoot()
    }

    private var headerDetail: String? {
        let overdue = visibleTasks.filter(\.isOverdue).count
        guard !visibleTasks.isEmpty else { return nil }
        if overdue == 0 { return "Nothing overdue" }
        return overdue == 1 ? "1 overdue" : "\(overdue) overdue"
    }

    private func markDone(_ task: PeriodicTask) {
        if store.logPeriodicTaskCompletion(taskID: task.id) == .completed {
            undoCoordinator.register(UndoToken(message: "Marked complete", kind: .periodicTask(task.id)))
        }
    }
}

#Preview {
    TasksView()
        .anchorPreview()
}
