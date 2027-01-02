import XCTest
@testable import KilitCore

final class ExtrasTests: XCTestCase {
    func testNotificationPlanRespectsOffsetsAndLimit() {
        let day = Fixtures.d1
        let times = [Fixtures.times(day), Fixtures.times(Fixtures.d2)]
        var settings = NotificationSettings()
        settings[.ogle] = NotificationPreference(minutesBefore: 15, ezan: true)
        settings[.aksam] = NotificationPreference(minutesBefore: 0, ezan: true)
        let now = Fixtures.date(day, 12, 0)
        let plan = NotificationPlanner().plan(times: times, settings: settings, now: now)
        // Bugün: öğle(15 dk önce), ikindi, akşam, yatsı; yarın: imsak, öğle, ikindi, akşam, yatsı. Güneş kapalı.
        XCTAssertEqual(plan.count, 9)
        XCTAssertEqual(plan.first?.date, Fixtures.date(day, 12, 52))
        XCTAssertEqual(plan.first?.title, "Öğle vaktine 15 dakika")
        XCTAssertFalse(plan.first!.ezan, "Ezan yalnızca vaktinde çalar")
        XCTAssertTrue(plan.first { $0.title == "Akşam vakti girdi" }!.ezan)
        XCTAssertEqual(plan.last?.body, "Hayırlı ibadetler.")

        let short = NotificationPlanner().plan(times: times, settings: settings, now: now, limit: 3)
        XCTAssertEqual(short.map(\.id), plan.prefix(3).map(\.id))
        XCTAssertTrue(short.last!.body.contains("uygulamayı bir kez açın"))
        XCTAssertEqual(short[1], plan[1])
        // Tam sığıyorsa uyarı gerekmez.
        XCTAssertEqual(NotificationPlanner().plan(times: times, settings: settings, now: now, limit: 9), plan)
    }

    /// Küresel üçgenden bağımsız denetim: Kâbe'nin yön vektörü, yerel doğu ve kuzey eksenlerine izdüşürülür.
    func testQiblaBearingMatchesVectorCalculation() {
        func unit(_ lat: Double, _ lng: Double) -> [Double] {
            let a = lat * .pi / 180, b = lng * .pi / 180
            return [cos(a) * cos(b), cos(a) * sin(b), sin(a)]
        }
        func dot(_ x: [Double], _ y: [Double]) -> Double { zip(x, y).map(*).reduce(0, +) }
        let kaaba = unit(Qibla.kaabaLatitude, Qibla.kaabaLongitude)
        var places = TurkeyProvinces.all.map { ($0.latitude, $0.longitude) }
        places += [(52.52, 13.40), (40.71, -74.0), (-33.87, 151.21), (-6.2, 106.85), (12.0, 39.0)]
        for (lat, lng) in places {
            let a = lat * .pi / 180, b = lng * .pi / 180
            let east = [-sin(b), cos(b), 0], north = [-sin(a) * cos(b), -sin(a) * sin(b), cos(a)]
            let expected = atan2(dot(kaaba, east), dot(kaaba, north)) * 180 / .pi
            let actual = Qibla.bearing(latitude: lat, longitude: lng)
            XCTAssertEqual(Qibla.turn(heading: expected, bearing: actual), 0, accuracy: 0.0001, "\(lat), \(lng)")
        }
    }

    func testQiblaTurnTakesShortWay() {
        XCTAssertEqual(Qibla.turn(heading: 150, bearing: 160), 10, accuracy: 1e-9)
        XCTAssertEqual(Qibla.turn(heading: 350, bearing: 10), 20, accuracy: 1e-9)
        XCTAssertEqual(Qibla.turn(heading: 10, bearing: 350), -20, accuracy: 1e-9)
        XCTAssertEqual(Qibla.turn(heading: 0, bearing: 180), 180, accuracy: 1e-9)
    }

    func testCompassQualityLimits() {
        XCTAssertEqual(Qibla.quality(error: -1), .unusable)
        XCTAssertEqual(Qibla.quality(error: 10), .precise)
        XCTAssertEqual(Qibla.quality(error: 10.5), .approximate)
        XCTAssertEqual(Qibla.quality(error: 20), .approximate)
        XCTAssertEqual(Qibla.quality(error: 21), .unusable)
    }

    /// Telefon sağa (saat yönünde) dönünce yön aynı miktarda artmalı; eğim sonucu değiştirmemeli.
    func testYawFollowsClockwiseTurn() {
        func yaw(clockwise degrees: Double, tilt: Double = 0) -> Double {
            // Başlangıçta y ekseni referansın x eksenine bakıyor; z yukarı, saat yönü eksi açı.
            let a = -degrees * .pi / 180, c = cos(tilt * .pi / 180)
            return Qibla.yaw(m21: cos(a) * c, m22: sin(a) * c)
        }
        XCTAssertEqual(Qibla.turn(heading: yaw(clockwise: 0), bearing: yaw(clockwise: 90)), 90, accuracy: 1e-9)
        XCTAssertEqual(Qibla.turn(heading: yaw(clockwise: 350), bearing: yaw(clockwise: 10)), 20, accuracy: 1e-9)
        XCTAssertEqual(yaw(clockwise: 70, tilt: 30), 70, accuracy: 1e-9)
        // Haritayla eşleştirme: telefon 200°'ye bakarken jiroskop 30° diyorsa fark 170°.
        XCTAssertEqual(Qibla.normalized(75 + Qibla.normalized(200 - 30)), 245, accuracy: 1e-9)
    }

    func testTiltFromGravity() {
        XCTAssertEqual(Qibla.tilt(gravityZ: -1), 0, accuracy: 1e-9)
        XCTAssertEqual(Qibla.tilt(gravityZ: 0), 90, accuracy: 1e-9)
        XCTAssertEqual(Qibla.tilt(gravityZ: 1.01), 180, accuracy: 1e-9)
        XCTAssertFalse(Qibla.isTooTilted(35, wasTilted: false))
        XCTAssertTrue(Qibla.isTooTilted(35, wasTilted: true))
        XCTAssertTrue(Qibla.isTooTilted(90, wasTilted: false))
        XCTAssertFalse(Qibla.isTooTilted(10, wasTilted: true))
    }

    func testKazaNeverNegative() {
        var k = KazaLog()
        k.addDays(2)
        XCTAssertEqual(k.total, 12)
        k.pray(.sabah, 5)
        XCTAssertEqual(k[.sabah], 0)
        XCTAssertEqual(k.total, 10)
    }

    func testKazaSetAndReset() {
        var k = KazaLog()
        k.addDays(3)
        k.set(.ogle, to: 1250)
        XCTAssertEqual(k[.ogle], 1250)
        XCTAssertEqual(k.total, 1265)
        k.set(.ogle, to: -4)
        XCTAssertEqual(k[.ogle], 0)
        k.reset()
        XCTAssertEqual(k.total, 0)
        XCTAssertEqual(k, KazaLog())
    }

    func testZikirRounds() {
        var z = ZikirState()
        for _ in 0..<32 { XCTAssertFalse(z.increment()) }
        XCTAssertTrue(z.increment())
        XCTAssertEqual(z.count(z.selectedID), 0)
        XCTAssertEqual(z.rounds[z.selectedID], 1)
    }

    func testZikirManualEntry() {
        var z = ZikirState()
        z.set(count: 12, rounds: 40)
        XCTAssertEqual(z.count(z.selectedID), 12)
        XCTAssertEqual(z.rounds[z.selectedID], 40)
        z.set(count: 33, rounds: -1)
        XCTAssertEqual(z.count(z.selectedID), 32)
        XCTAssertEqual(z.rounds[z.selectedID], 0)
        z.selectedID = "serbest"
        z.set(count: 250, rounds: 3)
        XCTAssertEqual(z.count("serbest"), 250)
        XCTAssertEqual(z.rounds["serbest"], 0)
    }

    func testSurahTable() {
        XCTAssertEqual(Surahs.names.count, 114)
        XCTAssertEqual(Surahs.ayahCounts.count, 114)
        XCTAssertEqual(Surahs.ayahCounts.reduce(0, +), 6236)
        let i = DailyVerse.index(for: Fixtures.d1, total: 6236)
        XCTAssertTrue((0..<6236).contains(i))
        XCTAssertEqual(i, DailyVerse.index(for: Fixtures.d1, total: 6236))
    }

    func testCuratedVersesAreValidAndDoNotRepeat() throws {
        let list = DailyVerse.curated
        XCTAssertEqual(Set(list.map { "\($0.surah):\($0.number)" }).count, 66)
        for v in list { XCTAssertTrue((1...Surahs.ayahCounts[v.surah - 1]).contains(v.number)) }
        let calendar = Fixtures.calendar
        let days = try (0..<66).map { try XCTUnwrap(Fixtures.d1.adding(days: $0, calendar: calendar)) }
        XCTAssertEqual(Set(days.map { DailyVerse.index(for: $0, total: 66) }).count, 66)
    }
}
