import XCTest
@testable import KilitCore

final class CompassHealthTests: XCTestCase {
    private let istanbul = MagneticModel.field(latitude: 41.01, longitude: 28.95, altitudeKm: 0, year: 2027)

    /// Telefon `heading` gerçek yönüne bakıyor, y ekseni çevresinde değil x ekseninde `pitch` kadar kalkık.
    private func phone(heading: Double, pitch: Double, disturbance: [Double] = [0, 0, 0]) -> (field: [Double], up: [Double]) {
        let h = heading * .pi / 180, p = pitch * .pi / 180, d = istanbul.declination * .pi / 180, i = istanbul.inclination * .pi / 180
        // Doğu, kuzey, yukarı.
        let world = [istanbul.total * cos(i) * sin(d), istanbul.total * cos(i) * cos(d), -istanbul.total * sin(i)]
        let x = [cos(h), -sin(h), 0.0], flat = [sin(h), cos(h), 0.0], up = [0.0, 0.0, 1.0]
        let y = (0..<3).map { flat[$0] * cos(p) + up[$0] * sin(p) }, z = (0..<3).map { up[$0] * cos(p) - flat[$0] * sin(p) }
        func dot(_ a: [Double], _ b: [Double]) -> Double { (0..<3).reduce(0) { $0 + a[$1] * b[$1] } }
        let axes = [x, y, z]
        return ((0..<3).map { dot(axes[$0], world) + disturbance[$0] }, axes.map { dot($0, up) })
    }

    func testCleanFieldIsHealthyInEveryDirection() throws {
        for heading in stride(from: 0.0, to: 360, by: 15) {
            for pitch in [0.0, 20, 38] {
                let r = phone(heading: heading, pitch: pitch)
                let m = try XCTUnwrap(CompassHealth.measure(field: r.field, up: r.up))
                XCTAssertEqual(Qibla.turn(heading: m.heading + istanbul.declination, bearing: heading), 0, accuracy: 0.01)
                XCTAssertEqual(m.inclination, istanbul.inclination, accuracy: 0.01)
                XCTAssertNil(CompassHealth.problem(field: r.field, up: r.up, expected: istanbul))
            }
        }
    }

    /// Alanı güçlendiren ya da zayıflatan mıknatıslar yakalanır.
    func testDisturbedStrengthIsCaught() {
        for d in [[0.0, 0, 20], [0, 0, -20], [40, 0, 0], [0, 45, 0], [-45, 10, 0]] {
            let r = phone(heading: 0, pitch: 0, disturbance: d)
            XCTAssertNotNil(CompassHealth.problem(field: r.field, up: r.up, expected: istanbul), "\(d)")
        }
    }

    /// Bina içindeki olağan sapma uyarı sebebi değildir.
    func testOrdinaryIndoorFieldIsTolerated() {
        let r = phone(heading: 0, pitch: 0, disturbance: [0, 0, 9])
        XCTAssertNil(CompassHealth.problem(field: r.field, up: r.up, expected: istanbul))
        XCTAssertNil(CompassHealth.problem(field: r.field, up: r.up, expected: istanbul, wasBad: true))
    }

    /// Bilinen sınır: yalnızca yönü çeviren alan tek ölçümde sağlıklı görünür; Güneş kontrolü bunun için var.
    func testRotatedFieldLooksHealthyWhenStill() throws {
        let r = phone(heading: 60, pitch: 0)
        XCTAssertNil(CompassHealth.problem(field: r.field, up: r.up, expected: istanbul))
        // Yatay alanı ters çeviren mıknatıs da böyle; ekran bunu iOS'un yönüyle karşılaştırarak uyarıya çevirir.
        let flipped = phone(heading: 0, pitch: 0, disturbance: [0, -60, 0])
        XCTAssertNil(CompassHealth.problem(field: flipped.field, up: flipped.up, expected: istanbul))
        XCTAssertTrue(CompassHealth.isSteady(offsets: [355, 2, 8, 359]))
        XCTAssertFalse(CompassHealth.isSteady(offsets: [350, 2, 15]))
        XCTAssertTrue(CompassHealth.isSteady(offsets: []))
    }

    func testRawSolutionIsCompared() {
        let r = phone(heading: 90, pitch: 10)
        XCTAssertEqual(CompassHealth.problem(field: r.field, up: r.up, expected: istanbul, solved: (90, 18)), .strength)
        XCTAssertEqual(CompassHealth.problem(field: r.field, up: r.up, expected: istanbul, solved: (140, 25)), .disagreement)
        XCTAssertNil(CompassHealth.problem(field: r.field, up: r.up, expected: istanbul, solved: (96, 24.5)))
    }

    func testSunPosition() {
        func sun(_ iso: String, _ lat: Double, _ lng: Double) -> (azimuth: Double, altitude: Double) {
            SunPosition.at(ISO8601DateFormatter().date(from: iso)!, latitude: lat, longitude: lng)
        }
        // NREL Solar Position Algorithm raporundaki örnek: Golden, Colorado, 17 Ekim 2003 12:30:30.
        let golden = sun("2003-10-17T19:30:30Z", 39.742476, -105.1786)
        XCTAssertEqual(golden.azimuth, 194.34, accuracy: 0.05)
        XCTAssertEqual(golden.altitude, 39.88, accuracy: 0.05)
        // Güneş yılda iki kez Kâbe'nin tam üstünden geçer (28 Mayıs 09:18 UTC): o an güneşin yönü kıbledir.
        for (lat, lng) in [(41.01, 28.95), (39.93, 32.86), (52.52, 13.4), (-6.2, 106.85)] {
            let s = sun("2027-05-28T09:18:00Z", lat, lng)
            XCTAssertEqual(Qibla.turn(heading: s.azimuth, bearing: Qibla.bearing(latitude: lat, longitude: lng)), 0, accuracy: 0.6)
        }
        XCTAssertFalse(SunPosition.isUsable(altitude: -3))
        XCTAssertFalse(SunPosition.isUsable(altitude: 75))
        XCTAssertTrue(SunPosition.isUsable(altitude: 25))
    }
}
