import AppIntents
import Foundation

// Shortcuts, Siri and Action-button intents (PLAN-018 step 8). They run in the app's process and use
// its one store connection; the logic is in `ShortcutActions`.

struct StoreUnavailableIntentError: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource {
        "Anchor couldn't open its data. Open the app to see why."
    }
}

@MainActor
enum IntentStore {
    static func open() throws -> LocalSwiftDataStore {
        guard case .success(let container) = AnchorContainer.shared else { throw StoreUnavailableIntentError() }
        return LocalSwiftDataStore(context: container.mainContext)
    }

    /// Reconciles reminders, the backup alarm, the widget snapshot and the Live Activity now: the
    /// process may be suspended before a delayed `refreshSoon` runs.
    static func reconcile(_ store: LocalSwiftDataStore) async {
        guard NotificationScheduler.automaticRefreshEnabled else { return }
        await NotificationScheduler.refresh(context: store.context, mayRequestAuthorization: false)
    }
}

struct GoingToBedIntent: AppIntent {
    static let title: LocalizedStringResource = "Going to bed"
    static let description = IntentDescription("Logs going to bed now, as the button on Today does.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = try IntentStore.open()
        let line = ShortcutActions.goingToBed(store: store)
        await IntentStore.reconcile(store)
        return .result(dialog: "\(line)")
    }
}

struct ImUpIntent: AppIntent {
    static let title: LocalizedStringResource = "I'm up"
    static let description = IntentDescription("Answers this morning's wake check, as I'm up on the notification does.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = try IntentStore.open()
        let line = ShortcutActions.imUp(store: store)
        await IntentStore.reconcile(store)
        return .result(dialog: "\(line)")
    }
}

struct StartWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Start workout"
    static let description = IntentDescription("Starts today's workout and opens it.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = try IntentStore.open()
        let (line, started) = ShortcutActions.startWorkout(store: store)
        if started {
            AnchorContainer.deepLinks.requestedRoute = .workout
        } else {
            AnchorContainer.deepLinks.todayRequested = true
        }
        await IntentStore.reconcile(store)
        return .result(dialog: "\(line)")
    }
}

/// The statuses the status sheet offers, without "Something else" (it needs a typed title).
enum StatusChoice: String, AppEnum {
    case working, meeting, studying, exercising, travelling, unavailable, runningLate, onBreak

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Status"
    static let caseDisplayRepresentations: [StatusChoice: DisplayRepresentation] = [
        .working: "Working",
        .meeting: "In a meeting",
        .studying: "Studying",
        .exercising: "Exercising",
        .travelling: "Travelling",
        .unavailable: "Unavailable",
        .runningLate: "Running late",
        .onBreak: "On a break"
    ]

    var kind: StatusKind {
        switch self {
        case .working: return .working
        case .meeting: return .meeting
        case .studying: return .studying
        case .exercising: return .exercising
        case .travelling: return .travelling
        case .unavailable: return .unavailable
        case .runningLate: return .runningLate
        case .onBreak: return .onBreak
        }
    }
}

struct LogStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Log status"
    static let description = IntentDescription("Sets what you're doing now, as the status sheet does.")

    @Parameter(title: "Status")
    var status: StatusChoice

    @Parameter(title: "Minutes", description: "Leave empty for Not sure (an hour).")
    var minutes: Int?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = try IntentStore.open()
        let line = ShortcutActions.logStatus(status.kind, minutes: minutes, store: store)
        await IntentStore.reconcile(store)
        return .result(dialog: "\(line)")
    }
}

struct AnchorShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GoingToBedIntent(),
            phrases: ["Going to bed in \(.applicationName)"],
            shortTitle: "Going to bed",
            systemImageName: "bed.double"
        )
        AppShortcut(
            intent: ImUpIntent(),
            phrases: ["I'm up in \(.applicationName)"],
            shortTitle: "I'm up",
            systemImageName: "sun.horizon"
        )
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: ["Start workout in \(.applicationName)"],
            shortTitle: "Start workout",
            systemImageName: "dumbbell"
        )
        AppShortcut(
            intent: LogStatusIntent(),
            phrases: ["Log status in \(.applicationName)"],
            shortTitle: "Log status",
            systemImageName: "clock"
        )
    }
}
