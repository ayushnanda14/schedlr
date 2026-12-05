import Foundation
import os
import SwiftData

/// On-device unified logging. Nothing here leaves the device.
/// Log operation names and error codes only, never personal record content.
enum AnchorLog {
    static let persistence = Logger(subsystem: "com.ayushnanda.Anchor", category: "persistence")
    static let notifications = Logger(subsystem: "com.ayushnanda.Anchor", category: "notifications")

    static func persistenceFailure(_ operation: String, _ error: Error) {
        let nsError = error as NSError
        persistence.error(
            "\(operation, privacy: .public) failed: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public) \(String(describing: error), privacy: .private)"
        )
    }

    /// `kind` is a reminder kind or operation name, never reminder text.
    static func notificationFailure(_ operation: String, kind: String = "", _ error: Error) {
        let nsError = error as NSError
        notifications.error(
            "\(operation, privacy: .public) \(kind, privacy: .public) failed: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)"
        )
    }
}

extension ModelContext {
    /// Saves, logging any failure instead of silently discarding it. Returns whether the save succeeded.
    @discardableResult
    func saveLogged(_ operation: String = #function) -> Bool {
        do {
            try save()
            return true
        } catch {
            AnchorLog.persistenceFailure("save in \(operation)", error)
            return false
        }
    }
}
