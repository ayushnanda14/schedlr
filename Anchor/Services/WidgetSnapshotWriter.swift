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
        let profile = store.fetchProfile()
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
            goals: goals,
            // Timed items only: a row without a time has nothing to show or to drop off at.
            later: today.later.filter { $0.startAt != nil }.prefix(5).map(item)
        )
    }

    /// Writes the snapshot and reloads the widgets, only when the content changed: the reload
    /// budget is limited. Errors are logged, never thrown.
    static func write(
        store: LocalSwiftDataStore,
        to url: URL? = WidgetSnapshot.groupFileURL,
        reload: () -> Void = { WidgetCenter.shared.reloadAllTimelines() }
    ) {
        // Nil: no app group here (or the unit-test host); nothing to write.
        guard let url else { return }
        let snapshot = snapshot(store: store)
        // Widgets judge freshness by generatedAt, so a file from an earlier day is rewritten even if unchanged.
        if let existing = WidgetSnapshot.read(from: url),
           existing.isCurrent(at: snapshot.generatedAt, calendar: store.clock.calendar),
           existing.hasSameContent(as: snapshot) { return }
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
