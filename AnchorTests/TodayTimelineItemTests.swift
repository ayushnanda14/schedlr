import XCTest
@testable import Anchor

final class TodayTimelineItemTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func item(start: Date?, end: Date?) -> TodayTimelineItem {
        TodayTimelineItem(id: UUID(), title: "Block", detail: "", startAt: start, endAt: end, kind: .taskBlock, isLocked: false)
    }

    func testProgressIsFractionOfRangeElapsed() {
        let block = item(start: start, end: start.addingTimeInterval(3600))
        XCTAssertEqual(block.progress(at: start.addingTimeInterval(900))!, 0.25, accuracy: 0.0001)
    }

    func testProgressClampsOutsideRange() {
        let block = item(start: start, end: start.addingTimeInterval(3600))
        XCTAssertEqual(block.progress(at: start.addingTimeInterval(-60)), 0)
        XCTAssertEqual(block.progress(at: start.addingTimeInterval(7200)), 1)
    }

    func testProgressIsNilWithoutAUsableRange() {
        XCTAssertNil(item(start: nil, end: nil).progress(at: start))
        XCTAssertNil(item(start: start, end: start).progress(at: start))
    }
}

final class TodayGlanceTests: XCTestCase {
    func testCountsDoneAndTotal() {
        let glance = TodayGlance(items: [
            .init(title: "A", isDone: true, streakDays: 0),
            .init(title: "B", isDone: false, streakDays: 0),
            .init(title: "C", isDone: true, streakDays: 0)
        ])
        XCTAssertEqual(glance.done, 2)
        XCTAssertEqual(glance.total, 3)
        XCTAssertEqual(glance.remaining, 1)
        XCTAssertNil(glance.bestStreak)
    }

    func testBestStreakPicksLongestThenTitleOrder() {
        let glance = TodayGlance(items: [
            .init(title: "Vitamins", isDone: false, streakDays: 5),
            .init(title: "Stretch", isDone: true, streakDays: 12),
            .init(title: "Floss", isDone: false, streakDays: 12)
        ])
        XCTAssertEqual(glance.bestStreak?.days, 12)
        XCTAssertEqual(glance.bestStreak?.title, "Floss")
    }

    func testDurationWording() {
        XCTAssertEqual(TodayFormat.duration(minutes: 45), "45 min")
        XCTAssertEqual(TodayFormat.duration(minutes: 60), "1 h")
        XCTAssertEqual(TodayFormat.duration(minutes: 90), "1 h 30 min")
    }

    func testDurationMinutesFromRange() {
        let start = Date(timeIntervalSince1970: 0)
        let item = TodayTimelineItem(id: UUID(), title: "B", detail: "", startAt: start,
                                     endAt: start.addingTimeInterval(5400), kind: .taskBlock, isLocked: false)
        XCTAssertEqual(item.durationMinutes, 90)
    }
}
