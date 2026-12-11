import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Status (PLAN-005)

    func currentStatus(at now: Date) -> StatusEvent? {
        // `now` is the minute boundary from TimelineView; a status set seconds ago starts after it.
        // Statuses never start in the future, so no start check is needed.
        openStatuses.first { $0.syncStatusRaw != SyncStatus.pendingDelete.rawValue }
    }

    func setStatus(_ kind: StatusKind, title: String, minutes: Int?) {
        let change = store.startStatus(kind, customTitle: title, expectedMinutes: minutes, item: statusItem)
        let name = kind == .custom && !title.isEmpty ? title : kind.displayName
        let since = "\(name) since \(store.clock.now.formatted(date: .omitted, time: .shortened))"
        registerStatusUndo(change, message: change.completionEventID == nil ? since : "\(since). Workout marked done.")
    }

    func endStatus() {
        guard let status = currentStatus(at: store.clock.now) else { return }
        let title = status.title
        registerStatusUndo(store.endCurrentStatus(), message: "Ended \(title)")
    }

    func stillGoing(_ minutes: Int) {
        registerStatusUndo(store.extendCurrentStatus(byMinutes: minutes), message: "Added \(minutes) min")
    }
}
