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
        XCTAssertEqual(NotificationPlanner().plan(times: times, settings: settings, now: now, limit: 3).count, 3)
    }

    func testKazaNeverNegative() {
        var k = KazaLog()
        k.addDays(2)
        XCTAssertEqual(k.total, 12)
        k.pray(.sabah, 5)
        XCTAssertEqual(k[.sabah], 0)
        XCTAssertEqual(k.total, 10)
    }

    func testZikirRounds() {
        var z = ZikirState()
        for _ in 0..<32 { XCTAssertFalse(z.increment()) }
        XCTAssertTrue(z.increment())
        XCTAssertEqual(z.count(z.selectedID), 0)
        XCTAssertEqual(z.rounds[z.selectedID], 1)
    }

    func testSurahTable() {
        XCTAssertEqual(Surahs.names.count, 114)
        XCTAssertEqual(Surahs.ayahCounts.count, 114)
        XCTAssertEqual(Surahs.ayahCounts.reduce(0, +), 6236)
        let i = DailyVerse.index(for: Fixtures.d1, total: 6236)
        XCTAssertTrue((0..<6236).contains(i))
        XCTAssertEqual(i, DailyVerse.index(for: Fixtures.d1, total: 6236))
    }
}
