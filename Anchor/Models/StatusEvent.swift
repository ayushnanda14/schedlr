import Foundation
import SwiftData

/// What the user reports they are doing, with when it started and ended (PLAN-005, schema V2).
/// An open status has no `endedAt`. Occupying statuses carry an `expectedEndAt` estimate that the
/// planner treats as busy time.
@Model
final class StatusEvent {
    var kindRaw: String = StatusKind.working.rawValue
    /// Title for a custom status; empty otherwise.
    var customTitle: String = ""
    var startedAt: Date = Date()
    var expectedEndAt: Date?
    var endedAt: Date?
    /// The time block the status was reported against, when there was one (a pause, for example).
    var timeBlockID: UUID?
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isDeleted: Bool = false
    var syncStatusRaw: String = SyncStatus.notSynced.rawValue

    var kind: StatusKind {
        get { StatusKind(rawValue: kindRaw) ?? .custom }
        set { kindRaw = newValue.rawValue }
    }

    init(
        kind: StatusKind,
        customTitle: String = "",
        startedAt: Date,
        expectedEndAt: Date? = nil,
        timeBlockID: UUID? = nil
    ) {
        self.kindRaw = kind.rawValue
        self.customTitle = customTitle
        self.startedAt = startedAt
        self.expectedEndAt = expectedEndAt
        self.timeBlockID = timeBlockID
        self.createdAt = startedAt
        self.updatedAt = startedAt
    }
}

extension StatusEvent: SyncableRecord {}
