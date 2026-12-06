import Foundation

protocol SyncableRecord: AnyObject {
    var id: UUID { get set }
    var createdAt: Date { get set }
    var updatedAt: Date { get set }
    var isDeleted: Bool { get set }
    var syncStatusRaw: String { get set }
}

extension SyncableRecord {
    var syncStatus: SyncStatus {
        get { SyncStatus(rawValue: syncStatusRaw) ?? .notSynced }
        set { syncStatusRaw = newValue.rawValue }
    }

    func markDirty(at date: Date = Date()) {
        updatedAt = date
        if syncStatus != .pendingDelete {
            syncStatus = .notSynced
        }
    }

    /// Whether this record was soft-deleted. Read this, not `isDeleted`: once a model is in a
    /// context, reading `isDeleted` in Swift gives SwiftData's own `PersistentModel.isDeleted`,
    /// which stays false for a soft delete. `#Predicate` / `@Query` filters on `isDeleted` read the
    /// stored flag and are fine (TD-019).
    var isSoftDeleted: Bool { syncStatus == .pendingDelete }

    func markDeleted(at date: Date = Date()) {
        isDeleted = true
        syncStatus = .pendingDelete
        updatedAt = date
    }
}
