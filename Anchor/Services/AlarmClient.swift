import AlarmKit
import Foundation
import SwiftUI

/// The slice of AlarmKit Anchor uses (PLAN-007), so tests can use a fake. `SystemAlarmClient`
/// is the only caller of `AlarmManager`.
protocol AlarmClient: Sendable {
    var authorization: AlarmAuthorization { get }
    func requestAuthorization() async -> AlarmAuthorization
    /// Alarms Anchor has scheduled that haven't rung yet, with their times.
    func scheduledAlarms() -> [UUID: Date]
    /// Throws `AlarmClientError.limitReached` when the system holds no more of Anchor's alarms.
    func schedule(id: UUID, at date: Date, title: String) async throws
    func cancel(id: UUID)
}

enum AlarmClientError: Error, Equatable {
    case limitReached
}

enum AlarmAuthorization: Equatable, Sendable {
    case notDetermined
    case denied
    case authorized
}

/// Anchor's alarms carry no metadata; the briefing is computed fresh when opened.
struct BriefingAlarmMetadata: AlarmMetadata {}

/// The alarm has one button, Stop. A second "Open briefing" button was tried in PLAN-007 step 1:
/// AlarmKit woke the app but its intent never ran, so the briefing notification, planned for the
/// same time and not moved by quiet hours, is the way in (your decision 2026-12-06).
struct SystemAlarmClient: AlarmClient {
    static let shared = SystemAlarmClient()

    var authorization: AlarmAuthorization {
        Self.map(AlarmManager.shared.authorizationState)
    }

    func requestAuthorization() async -> AlarmAuthorization {
        do {
            return Self.map(try await AlarmManager.shared.requestAuthorization())
        } catch {
            // Thrown when a request is already showing; the caller reads the state again later.
            AnchorLog.notificationFailure("AlarmKit requestAuthorization", error)
            return authorization
        }
    }

    func scheduledAlarms() -> [UUID: Date] {
        let alarms = (try? AlarmManager.shared.alarms) ?? []
        var result: [UUID: Date] = [:]
        for alarm in alarms where alarm.state == .scheduled {
            if case .fixed(let date)? = alarm.schedule {
                result[alarm.id] = date
            } else {
                // Not one of Anchor's fixed alarms (none are made today): report it so it gets cancelled.
                result[alarm.id] = .distantPast
            }
        }
        return result
    }

    func schedule(id: UUID, at date: Date, title: String) async throws {
        let resource = LocalizedStringResource(stringLiteral: title)
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: resource)
        } else {
            let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle")
            alert = AlarmPresentation.Alert(title: resource, stopButton: stop)
        }
        let attributes = AlarmAttributes<BriefingAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert),
            tintColor: AnchorColor.accentStrong
        )
        do {
            _ = try await AlarmManager.shared.schedule(
                id: id,
                configuration: .alarm(schedule: .fixed(date), attributes: attributes)
            )
        } catch AlarmManager.AlarmError.maximumLimitReached {
            throw AlarmClientError.limitReached
        }
    }

    func cancel(id: UUID) {
        do {
            try AlarmManager.shared.cancel(id: id)
        } catch {
            AnchorLog.notificationFailure("AlarmKit cancel", error)
        }
    }

    private static func map(_ state: AlarmManager.AuthorizationState) -> AlarmAuthorization {
        switch state {
        case .authorized: return .authorized
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }
}
