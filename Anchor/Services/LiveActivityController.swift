import ActivityKit
import Foundation
import UIKit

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
    /// mark Done (a time block, not a buffer); never in Away. Started at most once per block:
    /// `lastStartedBlockID` keeps one the user swiped away from coming back.
    static func decide(
        current: TodayTimelineItem?,
        isAway: Bool,
        isPaused: Bool,
        existing: (blockID: UUID, state: NowActivityAttributes.ContentState)?,
        lastStartedBlockID: UUID?,
        now: Date
    ) -> LiveActivityDecision {
        var wanted: (blockID: UUID, state: NowActivityAttributes.ContentState)?
        if !isAway, let current, current.kind != .buffer,
           let blockID = current.timeBlockID, let end = current.endAt, end > now {
            wanted = (blockID, .init(title: current.title, endAt: end, isPaused: isPaused))
        }
        switch (existing, wanted) {
        case (nil, nil): return .none
        case (nil, let wanted?):
            return wanted.blockID == lastStartedBlockID ? .none : .start(blockID: wanted.blockID, state: wanted.state)
        case (_?, nil): return .end
        case (let existing?, let wanted?):
            if existing.blockID != wanted.blockID { return .replace(blockID: wanted.blockID, state: wanted.state) }
            return existing.state == wanted.state ? .none : .update(wanted.state)
        }
    }
}

/// Starts, updates and ends the Live Activity for the block in Now (PLAN-018 step 13). Runs at the
/// end of every reminder refresh, which follows app-active and every write on Today.
/// Known limit: no refresh runs at a block boundary while the app stays in the foreground, so the
/// activity goes stale (the extension shows "Ended") until the next write or app-active.
@MainActor
enum LiveActivityController {
    static let startedBlockIDKey = "liveActivity.startedBlockID"

    static func sync(store: LocalSwiftDataStore) async {
        let now = store.clock.now
        let profile = store.fetchProfile()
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
            isPaused: store.currentStatus().map { $0.kind == .onBreak && $0.timeBlockID == current?.timeBlockID } ?? false,
            existing: activity.map { ($0.attributes.blockID, $0.content.state) },
            lastStartedBlockID: UserDefaults.standard.string(forKey: startedBlockIDKey).flatMap(UUID.init(uuidString:)),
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

    /// Needs the app in the foreground: from the background it is skipped, and the next app-active
    /// refresh starts it.
    private static func start(blockID: UUID, state: NowActivityAttributes.ContentState) {
        guard UIApplication.shared.applicationState == .active else { return }
        do {
            _ = try ActivityKit.Activity.request(
                attributes: NowActivityAttributes(blockID: blockID),
                content: ActivityContent(state: state, staleDate: state.endAt)
            )
            UserDefaults.standard.set(blockID.uuidString, forKey: startedBlockIDKey)
        } catch {
            AnchorLog.notificationFailure("start Live Activity", error)
        }
    }
}
