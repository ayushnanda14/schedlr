import Foundation
import SwiftData

/// The first run of schema V4 (PLAN-007): if you had turned every other reminder type off, the
/// briefing and its alarm start off too, so the update doesn't bring a new daily notification or a
/// permission prompt (your decision 2026-12-06, "Yes, keep them off"). Runs once per install.
@MainActor
enum BriefingUpgrade {
    static let markerKey = "briefing.upgradeDefaultsApplied"

    /// Where the "done" marker lives: the app's defaults, but nothing in unit or UI tests, so tests
    /// never write the marker into the app's real defaults.
    static var markerDefaults: UserDefaults? {
        let insideUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard !insideUnitTests, !LaunchMode.isUITesting else { return nil }
        return .standard
    }

    /// Returns true when it turned the briefing off.
    @discardableResult
    static func applyOnce(in context: ModelContext, defaults: UserDefaults) -> Bool {
        guard !defaults.bool(forKey: markerKey) else { return false }
        let prefs = ((try? context.fetch(FetchDescriptor<NotificationPreferences>())) ?? []).first { !$0.isDeleted }
        // No preferences row yet: try again on the next run, once it exists.
        guard let prefs else { return false }
        defaults.set(true, forKey: markerKey)
        let othersOff = !prefs.gymEnabled && !prefs.movementEnabled && !prefs.bedtimeEnabled
            && !prefs.periodicTasksEnabled && !prefs.blockRemindersEnabled
        guard othersOff else { return false }
        prefs.briefingEnabled = false
        prefs.briefingAlarmEnabled = false
        prefs.briefingAlarmCardAnswered = true
        prefs.updatedAt = Date()
        context.saveLogged()
        return true
    }
}

/// The first run of schema V6 (PLAN-012, P12-E): the wake check and the sleep question start on for
/// installs that had the wake alarm on, and off otherwise. Runs once per install; a fresh install gets
/// the same result from its defaults.
@MainActor
enum WakeCheckUpgrade {
    static let markerKey = "wakeCheck.upgradeDefaultsApplied"

    static func applyOnce(in context: ModelContext, defaults: UserDefaults) {
        guard !defaults.bool(forKey: markerKey) else { return }
        let prefs = ((try? context.fetch(FetchDescriptor<NotificationPreferences>())) ?? []).first { !$0.isDeleted }
        // No preferences row yet: try again on the next run, once it exists.
        guard let prefs else { return }
        defaults.set(true, forKey: markerKey)
        prefs.wakeCheckEnabled = prefs.briefingAlarmEnabled
        prefs.sleepQuestionEnabled = prefs.briefingAlarmEnabled
        prefs.updatedAt = Date()
        context.saveLogged()
    }
}
