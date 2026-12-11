import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]
    @State private var showOnboarding = false
    @State private var store: LocalSwiftDataStore?
    @State private var undoCoordinator = UndoCoordinator()

    var body: some View {
        Group {
            if let store {
                ContentView()
                    .environment(store)
                    .environment(undoCoordinator)
                    .fullScreenCover(isPresented: $showOnboarding) {
                        OnboardingView { age, sex, wantsAlarm in
                            createProfile(age: age, sex: sex, wantsAlarm: wantsAlarm)
                        }
                    }
            } else {
                ProgressView()
                    .tint(AnchorColor.accentStrong)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AnchorScreenBackground())
            }
        }
        .background(AnchorColor.background.ignoresSafeArea())
        .onAppear {
            if store == nil {
                store = LocalSwiftDataStore(context: modelContext)
                do {
                    try SeedData.seedIfNeeded(context: modelContext)
                } catch {
                    AnchorLog.persistenceFailure("seedIfNeeded on appear", error)
                }
                #if DEBUG
                if LaunchMode.seedsCurrentBlock, let store {
                    UITestFixtures.addCurrentBlock(store: store)
                }
                if let kind = LaunchMode.seededGoalSessionKind, let store {
                    UITestFixtures.addCurrentGoalSession(store: store, kind: kind)
                }
                if LaunchMode.seedsOverrunningGoal, let store {
                    UITestFixtures.addOverrunningGoal(store: store)
                }
                if LaunchMode.seedsIgnoredWorkoutReminders, let store {
                    UITestFixtures.addIgnoredWorkoutReminders(store: store)
                }
                if LaunchMode.makesTodayAWorkoutDay, let store {
                    UITestFixtures.makeTodayAWorkoutDay(store: store)
                }
                #endif
            }
            showOnboarding = profiles.isEmpty
            refreshNotifications()
        }
        .onChange(of: profiles.count) { _, count in
            showOnboarding = count == 0
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refreshNotifications()
            } else if phase == .background {
                BackgroundRefresh.schedule()
            }
        }
    }

    private func createProfile(age: Int, sex: Sex, wantsAlarm: Bool) {
        let profile = UserProfile(age: age, sex: sex)
        modelContext.insert(profile)
        do {
            try SeedData.seedIfNeeded(context: modelContext)
            try modelContext.save()
            showOnboarding = false
            // Answers the alarm offer (prompting only on Allow), then reschedules.
            let context = modelContext
            Task { await BriefingAlarmScheduler.answerOffer(allow: wantsAlarm, context: context) }
        } catch {
            AnchorLog.persistenceFailure("createProfile", error)
        }
    }

    private func refreshNotifications() {
        NotificationScheduler.refreshSoon(context: modelContext)
    }
}

#Preview {
    RootView()
        .anchorPreview()
}
