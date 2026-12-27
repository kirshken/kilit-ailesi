import Foundation
@testable import KilitCore

enum Fixtures {
    static var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c
    }()

    static func date(_ day: DayKey, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))!
    }

    /// İstanbul için yaklaşık kış vakitleri (yalnızca test verisi).
    static func times(_ day: DayKey) -> DailyPrayerTimes {
        DailyPrayerTimes(
            day: day,
            imsak: date(day, 6, 40),
            gunes: date(day, 8, 13),
            ogle: date(day, 13, 7),
            ikindi: date(day, 15, 25),
            aksam: date(day, 17, 49),
            yatsi: date(day, 19, 15)
        )
    }

    static let d1 = DayKey(year: 2027, month: 1, day: 10)
    static let d2 = DayKey(year: 2027, month: 1, day: 11)
}
