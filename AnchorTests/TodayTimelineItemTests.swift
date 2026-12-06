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

final class WeightTrendTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: Date(timeIntervalSince1970: 1_800_000_000))!
    }

    func testEmptyHasNoLatestOrChange() {
        let trend = WeightTrend(points: [], calendar: calendar)
        XCTAssertNil(trend.latest)
        XCTAssertNil(trend.changeText)
    }

    func testChangeComparesAgainstLastWeighInOutsideWindow() {
        let trend = WeightTrend(points: [
            .init(date: day(-40), kg: 86.0),
            .init(date: day(-30), kg: 85.5),
            .init(date: day(-7), kg: 85.0),
            .init(date: day(0), kg: 84.3)
        ], windowDays: 28, calendar: calendar)
        XCTAssertEqual(trend.latest?.kg, 84.3)
        XCTAssertEqual(trend.comparedTo, day(-30))
        XCTAssertEqual(trend.changeText, "\u{2212}1.2 kg")
    }

    func testSparseWeighInsCompareAgainstTheOlderDate() {
        // Weigh-ins months apart: the change spans the whole gap, so Progress words it with
        // `comparedTo` rather than "in 4 weeks".
        let trend = WeightTrend(points: [
            .init(date: day(-150), kg: 90.0),
            .init(date: day(0), kg: 85.0)
        ], windowDays: 28, calendar: calendar)
        XCTAssertEqual(trend.comparedTo, day(-150))
        XCTAssertEqual(trend.changeText, "\u{2212}5.0 kg")
    }

    func testNoChangeWhenEverythingIsRecent() {
        let trend = WeightTrend(points: [
            .init(date: day(-3), kg: 85.0),
            .init(date: day(0), kg: 85.4)
        ], calendar: calendar)
        XCTAssertNil(trend.change)
    }

    func testGainAndFlatWording() {
        let gain = WeightTrend(points: [.init(date: day(-30), kg: 80), .init(date: day(0), kg: 80.44)], calendar: calendar)
        XCTAssertEqual(gain.changeText, "+0.4 kg")
        let flat = WeightTrend(points: [.init(date: day(-30), kg: 80), .init(date: day(0), kg: 80.02)], calendar: calendar)
        XCTAssertEqual(flat.changeText, "No change")
    }
}
