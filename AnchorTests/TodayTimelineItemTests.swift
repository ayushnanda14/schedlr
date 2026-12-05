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
