import XCTest
@testable import KilitCore

final class AgeLimitTests: XCTestCase {
    func testEvaluate() {
        XCTAssertEqual(AgeLimit.evaluate(lower: 13, upper: nil), .oldEnough)
        XCTAssertEqual(AgeLimit.evaluate(lower: 18, upper: nil), .oldEnough)
        XCTAssertEqual(AgeLimit.evaluate(lower: 13, upper: 15), .oldEnough)
        XCTAssertEqual(AgeLimit.evaluate(lower: nil, upper: 12), .tooYoung)
        XCTAssertEqual(AgeLimit.evaluate(lower: nil, upper: 13), .tooYoung)
        XCTAssertEqual(AgeLimit.evaluate(lower: 0, upper: 12), .tooYoung)
        XCTAssertEqual(AgeLimit.evaluate(lower: nil, upper: nil), .unknown)
        XCTAssertEqual(AgeLimit.evaluate(lower: 10, upper: 17), .unknown)
    }
}
