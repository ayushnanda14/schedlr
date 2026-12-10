import SwiftUI
import SwiftData

/// The tabs (PLAN-001 D-06, PLAN-006 step 5): Today · Plan · Goals · Progress · Settings.
enum AppTab: Hashable {
    case today
    case plan
    case goals
    case progress
    case settings
}

/// Screens pushed under the Plan tab. Notification actions deep-link to these.
enum PlanRoute: Hashable {
    case workout
    case nutrition
    case skincare
    case houseTasks
}

struct ContentView: View {
    @State private var selectedTab: AppTab = .today
    @State private var planPath: [PlanRoute] = []
    @State private var capture = AnchorCapturePresentation()
    @Environment(DeepLinkInbox.self) private var deepLinks: DeepLinkInbox?

    var body: some View {
        tabChrome
            .environment(capture)
            .onAppear(perform: consumeDeepLink)
            .onChange(of: deepLinks?.requestedRoute) { _, _ in consumeDeepLink() }
            .onChange(of: deepLinks?.briefingRequested) { _, _ in consumeDeepLink() }
            .onChange(of: deepLinks?.todayRequested) { _, _ in consumeDeepLink() }
    }

    /// A notification action (gym Start) may ask for a screen, including on a cold launch.
    /// The briefing request is left for Today, which opens the sheet and clears it.
    private func consumeDeepLink() {
        if deepLinks?.briefingRequested == true {
            selectedTab = .today
        }
        if deepLinks?.todayRequested == true {
            selectedTab = .today
            deepLinks?.todayRequested = false
        }
        guard let route = deepLinks?.requestedRoute else { return }
        selectedTab = .plan
        planPath = [route]
        deepLinks?.requestedRoute = nil
    }

    @ViewBuilder
    private var tabChrome: some View {
        let tabs = TabView(selection: $selectedTab) {
            Tab("Today", systemImage: "sun.max", value: AppTab.today) {
                TodayView()
            }
            .accessibilityIdentifier(AnchorAID.tabToday)

            Tab("Plan", systemImage: "calendar", value: AppTab.plan) {
                NavigationStack(path: $planPath) {
                    PlanHomeView()
                        .navigationDestination(for: PlanRoute.self) { route in
                            PlanRouteDestination(route: route)
                        }
                }
            }
            .accessibilityIdentifier(AnchorAID.tabPlan)

            Tab("Goals", systemImage: "target", value: AppTab.goals) {
                NavigationStack {
                    GoalsHomeView()
                }
            }
            .accessibilityIdentifier(AnchorAID.tabGoals)

            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
                NavigationStack {
                    ProgressHomeView()
                }
            }
            .accessibilityIdentifier(AnchorAID.tabProgress)

            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                SettingsView()
            }
            .accessibilityIdentifier(AnchorAID.tabSettings)
        }
        .tint(AnchorColor.accentStrong)
        .background(AnchorColor.background)
        .anchorTabViewChrome()

        if #available(iOS 26.1, *) {
            tabs.tabViewBottomAccessory(isEnabled: selectedTab == .today) {
                TodayBottomBar()
            }
        } else {
            tabs.tabViewBottomAccessory {
                if selectedTab == .today {
                    TodayBottomBar()
                }
            }
        }
    }
}

/// Maps a Plan route to its existing screen.
struct PlanRouteDestination: View {
    let route: PlanRoute

    var body: some View {
        switch route {
        case .workout: WorkoutView()
        case .nutrition: NutritionView()
        case .skincare: SkincareView()
        case .houseTasks: TasksView()
        }
    }
}

#Preview {
    ContentView()
        .anchorPreview()
}
