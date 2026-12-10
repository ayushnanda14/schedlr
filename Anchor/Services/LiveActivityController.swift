import ActivityKit
import Foundation

/// What to do with the Live Activity, decided apart from ActivityKit so it can be tested.
enum LiveActivityDecision: Equatable {
    case none
    case start(blockID: UUID, state: NowActivityAttributes.ContentState)
    case update(NowActivityAttributes.ContentState)
    /// End the one showing (another block, or none).
    case end
    /// End the one showing and start one for the block now in Now.
    case replace(blockID: UUID, state: NowActivityAttributes.ContentState)

    /// One activity, for the block in Now while it has an end ahead. Only blocks the Now card can
    /// mark Done (a time block, not a buffer); never in Away.
    static func decide(
        current: TodayTimelineItem?,
        isAway: Bool,
        isPaused: Bool,
        existing: (blockID: UUID, state: NowActivityAttributes.ContentState)?,
        now: Date
    ) -> LiveActivityDecision {
        var wanted: (blockID: UUID, state: NowActivityAttributes.ContentState)?
        if !isAway, let current, current.kind != .buffer,
           let blockID = current.timeBlockID, let end = current.endAt, end > now {
            wanted = (blockID, .init(title: current.title, endAt: end, isPaused: isPaused))
        }
        switch (existing, wanted) {
        case (nil, nil): return .none
        case (nil, let wanted?): return .start(blockID: wanted.blockID, state: wanted.state)
        case (_?, nil): return .end
        case (let existing?, let wanted?):
            if existing.blockID != wanted.blockID { return .replace(blockID: wanted.blockID, state: wanted.state) }
            return existing.state == wanted.state ? .none : .update(wanted.state)
        }
    }
}

/// Starts, updates and ends the Live Activity for the block in Now (PLAN-018 step 13). Runs at the
/// end of every reminder refresh, which follows app-active and every write on Today.
@MainActor
enum LiveActivityController {
    static func sync(store: LocalSwiftDataStore) async {
        let now = store.clock.now
        let profile = store.fetch(UserProfile.self).first { $0.syncStatus != .pendingDelete }
        let isAway = profile?.currentMode == .away
        let current = profile.map { store.todaySnapshot(at: now, profile: $0).current } ?? nil
        let running = ActivityKit.Activity<NowActivityAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        // At most one: end any extras.
        for extra in running.dropFirst() {
            await extra.end(nil, dismissalPolicy: .immediate)
        }
        let activity = running.first
        let decision = LiveActivityDecision.decide(
            current: current,
            isAway: isAway || !ActivityAuthorizationInfo().areActivitiesEnabled,
            isPaused: store.currentStatus()?.kind == .onBreak,
            existing: activity.map { ($0.attributes.blockID, $0.content.state) },
            now: now
        )
        switch decision {
        case .none:
            break
        case .start(let blockID, let state):
            start(blockID: blockID, state: state)
        case .update(let state):
            await activity?.update(ActivityContent(state: state, staleDate: state.endAt))
        case .end:
            await activity?.end(nil, dismissalPolicy: .immediate)
        case .replace(let blockID, let state):
            await activity?.end(nil, dismissalPolicy: .immediate)
            start(blockID: blockID, state: state)
        }
    }

    /// Needs the app in the foreground; from the background it fails, and the next app-active
    /// refresh starts it.
    private static func start(blockID: UUID, state: NowActivityAttributes.ContentState) {
        do {
            _ = try ActivityKit.Activity.request(
                attributes: NowActivityAttributes(blockID: blockID),
                content: ActivityContent(state: state, staleDate: state.endAt)
            )
        } catch {
            AnchorLog.notificationFailure("start Live Activity", error)
        }
    }
}
