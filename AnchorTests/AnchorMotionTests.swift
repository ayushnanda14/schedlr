import XCTest
@testable import Anchor

final class AnchorMotionTests: XCTestCase {
    func testReduceMotionRemovesTheCurves() {
        XCTAssertNil(AnchorMotion.fade(true))
        XCTAssertNil(AnchorMotion.snappy(true))
        XCTAssertNotNil(AnchorMotion.fade(false))
        XCTAssertNotNil(AnchorMotion.snappy(false))
    }
}
