import XCTest
@testable import KilitCore

final class RamadanTests: XCTestCase {
    private let calendar = Fixtures.calendar

    func testRamadan1448Days() {
        let days = RamadanCalendar.days(around: DayKey(year: 2026, month: 12, day: 29), calendar: calendar)
        XCTAssertEqual(days.first?.description, "2027-02-08", "Diyanet: Ramazan 8 Şubat 2027")
        XCTAssertEqual(days.last?.description, "2027-03-08", "Bayram 9 Mart 2027")
        XCTAssertEqual(RamadanCalendar.kadirEvening(in: days)?.description, "2027-03-05", "Kadir Gecesi 5 Mart 2027")
        // Ramazan'ın ortasından sorulunca da aynı ay.
        let mid = RamadanCalendar.days(around: DayKey(year: 2027, month: 2, day: 20), calendar: calendar)
        XCTAssertEqual(mid, days)
    }

    func testMissedFastsMoveToKazaOnce() {
        let days = RamadanCalendar.days(around: DayKey(year: 2027, month: 2, day: 10), calendar: calendar)
        var log = RamadanLog()
        var kaza = KazaLog()
        log.setFast(.kept, on: days[0])
        log.setFast(.missed, on: days[1])
        log.setFast(.excused, on: days[2])
        XCTAssertEqual(log.moveMissed(in: days, to: &kaza), 2)
        XCTAssertEqual(kaza[.oruc], 2)
        XCTAssertEqual(log.moveMissed(in: days, to: &kaza), 0)
        XCTAssertEqual(kaza[.oruc], 2)
        var namaz = KazaLog()
        namaz.addDays(1)
        XCTAssertEqual(namaz[.oruc], 0, "Gün ekleme oruca dokunmaz")
    }

    func testSahurAndKadirNotifications() {
        let days = RamadanCalendar.days(around: DayKey(year: 2027, month: 2, day: 1), calendar: calendar)
        let times = days.compactMap { DiyanetCalculator().times(for: $0, at: TurkeyProvinces.istanbul) }
        let now = Fixtures.date(DayKey(year: 2027, month: 2, day: 1), 12, 0)
        let plan = RamadanNotificationPlanner().plan(times: times,
                                                     settings: RamadanNotificationSettings(sahurMinutesBefore: 45),
                                                     now: now, calendar: calendar, limit: 40)
        XCTAssertEqual(plan.filter { $0.id.contains("sahur") }.count, days.count)
        XCTAssertEqual(plan.first?.date, times[0].imsak.addingTimeInterval(-45 * 60))
        XCTAssertTrue(plan.contains { $0.id.contains("kadir.2027-03-05") })
    }
}
