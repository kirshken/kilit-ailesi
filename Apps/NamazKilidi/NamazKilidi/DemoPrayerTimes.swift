import Foundation
import KilitCore

/// GEÇİCİ deneme verisi. Gerçek vakitler Diyanet'in vakit servisinden gelecek.
/// Bu veriyle uygulama yayınlanmamalı: vakitler yaklaşık, sabit ve şehirden bağımsız.
enum DemoPrayerTimes {
    static func make(from start: DayKey, days: Int, calendar: Calendar) -> [DailyPrayerTimes] {
        (0..<days).compactMap { offset in
            guard let day = start.adding(days: offset, calendar: calendar),
                  let base = day.startDate(calendar: calendar) else { return nil }
            func at(_ h: Int, _ m: Int) -> Date { base.addingTimeInterval(TimeInterval(h * 3600 + m * 60)) }
            return DailyPrayerTimes(day: day,
                                    imsak: at(6, 40), gunes: at(8, 13), ogle: at(13, 7),
                                    ikindi: at(15, 25), aksam: at(17, 49), yatsi: at(19, 15))
        }
    }
}
