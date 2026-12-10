import Foundation
import WidgetKit

/// Writes what the widgets show into the app group (ADR-002), from the same store functions as
/// Today and Goals. Runs after every reminder refresh.
@MainActor
enum WidgetSnapshotWriter {
    static func snapshot(store: LocalSwiftDataStore) -> WidgetSnapshot {
        let now = store.clock.now
        let goals = store.fetchGoals(includeArchived: true)
            .filter { !store.isPaused($0) }
            .map { goal in
                let progress = store.weekProgress(for: goal, now: now)
                return WidgetSnapshot.Goal(title: goal.title, done: progress.completedSessions, target: progress.target.sessions)
            }
        let profile = store.fetch(UserProfile.self).first { $0.syncStatus != .pendingDelete }
        // Away hides Today's schedule, the status line with it.
        guard let profile, profile.currentMode != .away else {
            return WidgetSnapshot(generatedAt: now, isAway: profile != nil, goals: goals)
        }
        let today = store.todaySnapshot(at: now, profile: profile)
        return WidgetSnapshot(
            generatedAt: now,
            current: today.current.map(item),
            next: today.next.map(item),
            status: store.currentStatus().map { WidgetSnapshot.Status(title: $0.title, since: $0.startedAt) },
            goals: goals
        )
    }

    /// Writes the snapshot and reloads the widgets, only when the content changed: the reload
    /// budget is limited. Errors are logged, never thrown.
    static func write(
        store: LocalSwiftDataStore,
        to url: URL? = WidgetSnapshot.groupFileURL,
        reload: () -> Void = { WidgetCenter.shared.reloadAllTimelines() }
    ) {
        guard let url else {
            AnchorLog.persistence.error("widget snapshot: no app group container")
            return
        }
        let snapshot = snapshot(store: store)
        if let existing = WidgetSnapshot.read(from: url), existing.hasSameContent(as: snapshot) { return }
        do {
            try snapshot.write(to: url)
            reload()
        } catch {
            AnchorLog.persistenceFailure("write widget snapshot", error)
        }
    }

    private static func item(_ item: TodayTimelineItem) -> WidgetSnapshot.Item {
        WidgetSnapshot.Item(title: item.title, startAt: item.startAt, endAt: item.endAt)
    }
}
