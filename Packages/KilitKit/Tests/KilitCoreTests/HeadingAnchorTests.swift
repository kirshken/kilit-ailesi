import XCTest
@testable import KilitCore

final class HeadingAnchorTests: XCTestCase {
    private func difference(_ a: Double?, _ b: Double) -> Double { a.map { abs(Qibla.turn(heading: $0, bearing: b)) } ?? 999 }

    /// Telefondan alınan gerçek kayıt: metal yanından ayrıldıktan sonra iOS'un yönü 15° geride.
    func testRecoversAtOnceWhereIOSLags() throws {
        // saniye, iOS, jiroskop, alandan
        let log: [(Double, Double, Double, Double)] = [
            (0, 48.5, 306.8, 65.9), (1, 19.2, 276.3, 35.9), (1.5, 16.8, 273.1, 31.6), (2, 23.2, 281.2, 40.5), (2.5, 24.6, 281.4, 38.9),
            (3, 28.2, 284.2, 40.4), (3.5, 30.7, 286.2, 42.1), (4, 34.6, 289.7, 45.6), (4.5, 33.3, 288.3, 43.7), (5, 31.5, 285.7, 41.3)]
        var anchor = HeadingAnchor()
        for (t, ios, yaw, field) in log {
            anchor.add(time: t, heading: field, yaw: yaw, isHealthy: true)
            guard t >= 2 else { continue }
            let found = try XCTUnwrap(anchor.heading(yaw: yaw, time: t))
            XCTAssertLessThan(difference(found.heading, field), 4)
            XCTAssertGreaterThan(difference(ios, field), 9)
        }
    }

    func testHoldsThroughDisturbanceThenExpires() throws {
        var anchor = HeadingAnchor()
        for i in 0..<30 { anchor.add(time: Double(i) / 10, heading: 355, yaw: 100, isHealthy: true) }
        for i in 30..<200 { anchor.add(time: Double(i) / 10, heading: 80, yaw: 100, isHealthy: false) }
        let held = try XCTUnwrap(anchor.heading(yaw: 130, time: 20))
        XCTAssertEqual(difference(held.heading, 25), 0, accuracy: 0.01)
        XCTAssertFalse(held.isLive)
        XCTAssertNil(anchor.heading(yaw: 130, time: 70))
    }

    func testNeedsTimeAndAgreement() {
        var anchor = HeadingAnchor()
        for i in 0..<10 { anchor.add(time: Double(i) / 10, heading: 40, yaw: 0, isHealthy: true) }
        XCTAssertNil(anchor.heading(yaw: 0, time: 1))
        anchor.reset()
        for i in 0..<40 { anchor.add(time: Double(i) / 10, heading: Double(i % 4) * 30, yaw: 0, isHealthy: true) }
        XCTAssertTrue(anchor.isUnsteady)
        XCTAssertNil(anchor.heading(yaw: 0, time: 4))
    }

    /// Tek tük sıçrama ve 0°/360° sınırı sonucu çekmez.
    func testOutliersAndWrap() {
        var anchor = HeadingAnchor()
        for i in 0..<40 { anchor.add(time: Double(i) / 10, heading: i % 9 == 0 ? 90 : (i % 2 == 0 ? 359 : 1), yaw: 0, isHealthy: true) }
        XCTAssertLessThan(difference(anchor.heading(yaw: 0, time: 4)?.heading, 0), 1.5)
    }
}
