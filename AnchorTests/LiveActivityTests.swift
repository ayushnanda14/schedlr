import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// The Live Activity's start/update/end rule and its buttons' writes (PLAN-018 step 13).
/// Monday 7 September 2026, UTC.
@MainActor
final class LiveActivityTests: XCTestCase {
    private let blockID = UUID()

    // MARK: - Decision

    private func item(blockID: UUID?, end: Date?, kind: TodayTimelineItem.Kind = .taskBlock) -> TodayTimelineItem {
        TodayTimelineItem(id: UUID(), title: "Write", detail: "", startAt: at(9), endAt: end, kind: kind, isLocked: false, timeBlockID: blockID)
    }

    private func state(end: Date = at(10), paused: Bool = false) -> NowActivityAttributes.ContentState {
        .init(title: "Write", endAt: end, isPaused: paused)
    }

    private func decide(
        _ current: TodayTimelineItem?,
        away: Bool = false,
        paused: Bool = false,
        existing: (UUID, NowActivityAttributes.ContentState)? = nil,
        lastStarted: UUID? = nil,
        now: Date = at(9, 30)
    ) -> LiveActivityDecision {
        LiveActivityDecision.decide(
            current: current,
            isAway: away,
            isPaused: paused,
            existing: existing.map { (blockID: $0.0, state: $0.1) },
            lastStartedBlockID: lastStarted,
            now: now
        )
    }

    func testStartsForTheCurrentBlock() {
        XCTAssertEqual(decide(item(blockID: blockID, end: at(10))), .start(blockID: blockID, state: state()))
    }

    func testASwipedAwayActivityDoesNotComeBackForTheSameBlock() {
        XCTAssertEqual(decide(item(blockID: blockID, end: at(10)), lastStarted: blockID), .none)
    }

    func testANewBlockStartsAfterADismissedOne() {
        let next = UUID()
        XCTAssertEqual(
            decide(item(blockID: next, end: at(11)), lastStarted: blockID),
            .start(blockID: next, state: state(end: at(11)))
        )
    }

    func testNothingWhenUnchanged() {
        XCTAssertEqual(decide(item(blockID: blockID, end: at(10)), existing: (blockID, state())), .none)
        XCTAssertEqual(decide(nil), .none)
    }

    func testUpdatesOnANewEnd() {
        XCTAssertEqual(
            decide(item(blockID: blockID, end: at(10, 15)), existing: (blockID, state())),
            .update(state(end: at(10, 15)))
        )
    }

    func testUpdatesWhenPausedAndResumed() {
        XCTAssertEqual(decide(item(blockID: blockID, end: at(10)), paused: true, existing: (blockID, state())), .update(state(paused: true)))
        XCTAssertEqual(decide(item(blockID: blockID, end: at(10)), existing: (blockID, state(paused: true))), .update(state()))
    }

    func testEndsWhenNothingIsCurrent() {
        XCTAssertEqual(decide(nil, existing: (blockID, state())), .end)
    }

    func testEndsOnceTheBlockHasEnded() {
        XCTAssertEqual(decide(item(blockID: blockID, end: at(10)), existing: (blockID, state()), now: at(10)), .end)
    }

    func testReplacesWhenAnotherBlockIsCurrent() {
        let other = UUID()
        XCTAssertEqual(
            decide(item(blockID: other, end: at(11)), existing: (blockID, state())),
            .replace(blockID: other, state: state(end: at(11)))
        )
    }

    func testNeverInAway() {
        XCTAssertEqual(decide(item(blockID: blockID, end: at(10)), away: true), .none)
        XCTAssertEqual(decide(item(blockID: blockID, end: at(10)), away: true, existing: (blockID, state())), .end)
    }

    func testNeverWithoutAnEndABlockOrForABuffer() {
        XCTAssertEqual(decide(item(blockID: blockID, end: nil)), .none)
        XCTAssertEqual(decide(item(blockID: nil, end: at(10))), .none)
        XCTAssertEqual(decide(item(blockID: blockID, end: at(10), kind: .buffer)), .none)
    }

    // MARK: - Buttons

    private func seeded() throws -> (ModelContainer, TimeBlock, TimeBlock) {
        let container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        container.mainContext.insert(UserProfile(age: 30, currentMode: .normal))
        let store = store(container)
        let write = try store.createActivity(ActivityDraft(title: "Write"))
        let current = try store.createTimeBlock(TimeBlockDraft(startAt: at(9), endAt: at(10), kind: .commitment, activityID: write.id))
        let later = try store.createTimeBlock(TimeBlockDraft(startAt: at(11), endAt: at(12), kind: .commitment, activityID: write.id))
        return (container, current, later)
    }

    private func store(_ container: ModelContainer) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: container.mainContext, clock: FixedAnchorClock(now: at(9, 30), calendar: GoalDomainTests.mondayFirst))
    }

    func testDoneMarksTheBlockDoneLikeTheNowCard() throws {
        let (container, current, _) = try seeded()
        defer { withExtendedLifetime(container) {} }
        let store = store(container)

        XCTAssertTrue(ShortcutActions.completeNowBlock(current.id.uuidString, store: store))
        XCTAssertTrue(store.completedTimeBlockIDs(on: at(9, 30)).contains(current.id))
        XCTAssertNil(store.todaySnapshot(at: at(9, 30), profile: store.fetch(UserProfile.self)[0]).current)
        XCTAssertFalse(ShortcutActions.completeNowBlock(current.id.uuidString, store: store), "No longer in Now")
    }

    func testPlus15ExtendsTheBlock() throws {
        let (container, current, _) = try seeded()
        defer { withExtendedLifetime(container) {} }

        XCTAssertTrue(ShortcutActions.extendNowBlock(current.id.uuidString, store: store(container)))
        XCTAssertEqual(current.endAt, at(10, 15))
    }

    func testAStaleBlockWritesNothing() throws {
        let (container, current, later) = try seeded()
        defer { withExtendedLifetime(container) {} }
        let store = store(container)

        XCTAssertFalse(ShortcutActions.completeNowBlock(later.id.uuidString, store: store))
        XCTAssertFalse(ShortcutActions.extendNowBlock(later.id.uuidString, store: store))
        XCTAssertFalse(ShortcutActions.extendNowBlock("not a uuid", store: store))
        XCTAssertTrue(store.completedTimeBlockIDs(on: at(9, 30)).isEmpty)
        XCTAssertEqual(later.endAt, at(12))
        XCTAssertEqual(current.endAt, at(10))
    }
}

/// Monday 7 September 2026.
private func at(_ hour: Int, _ minute: Int = 0) -> Date {
    GoalDomainTests.mondayFirst.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: hour, minute: minute))!
}
