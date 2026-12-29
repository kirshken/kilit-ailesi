import Foundation
import KilitCore

/// Ana ekrandaki altı satır: İmsak ve Güneş dahil.
enum TimeSlot: CaseIterable, Hashable {
    case imsak, gunes, ogle, ikindi, aksam, yatsi

    var title: String {
        switch self {
        case .imsak: return "İmsak"
        case .gunes: return "Güneş"
        case .ogle: return "Öğle"
        case .ikindi: return "İkindi"
        case .aksam: return "Akşam"
        case .yatsi: return "Yatsı"
        }
    }

    var symbol: String {
        switch self {
        case .imsak: return "moon.haze.fill"
        case .gunes: return "sunrise.fill"
        case .ogle: return "sun.max.fill"
        case .ikindi: return "sun.haze.fill"
        case .aksam: return "sunset.fill"
        case .yatsi: return "moon.stars.fill"
        }
    }

    /// İmsak sabah namazının vaktidir; Güneş bir namaz vakti değildir.
    var prayer: Prayer? {
        switch self {
        case .imsak: return .sabah
        case .gunes: return nil
        case .ogle: return .ogle
        case .ikindi: return .ikindi
        case .aksam: return .aksam
        case .yatsi: return .yatsi
        }
    }

    func date(in t: DailyPrayerTimes) -> Date {
        switch self {
        case .imsak: return t.imsak
        case .gunes: return t.gunes
        case .ogle: return t.ogle
        case .ikindi: return t.ikindi
        case .aksam: return t.aksam
        case .yatsi: return t.yatsi
        }
    }
}

/// Belli bir an için: şu an hangi vakitteyiz, sıradaki ne.
struct PrayerMoment {
    let current: TimeSlot?
    let currentStart: Date?
    let next: TimeSlot
    let nextDate: Date

    init?(now: Date, today: DailyPrayerTimes?, tomorrow: DailyPrayerTimes?) {
        guard let today else { return nil }
        let slots = TimeSlot.allCases.map { ($0, $0.date(in: today)) }
        let passed = slots.last { $0.1 <= now }
        current = passed?.0
        currentStart = passed?.1
        if let upcoming = slots.first(where: { $0.1 > now }) {
            next = upcoming.0
            nextDate = upcoming.1
        } else if let tomorrow {
            next = .imsak
            nextDate = tomorrow.imsak
        } else {
            return nil
        }
    }

    /// Şu anki vaktin geçen kısmı (0...1).
    func progress(at now: Date) -> Double {
        guard let start = currentStart else { return 0 }
        let total = nextDate.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        return min(1, max(0, now.timeIntervalSince(start) / total))
    }
}

enum TurkishDate {
    static func gregorian(_ date: Date, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "d MMMM EEEE"
        return f.string(from: date)
    }

    static func time(_ date: Date, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.timeZone = calendar.timeZone
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func short(_ day: DayKey, calendar: Calendar) -> String {
        guard let date = day.startDate(calendar: calendar) else { return day.description }
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.timeZone = calendar.timeZone
        f.dateFormat = "d MMM yyyy"
        return f.string(from: date)
    }
}

typealias KilitCoreNotificationPreference = NotificationPreference

enum KilitCoreSlots {
    static let all = NotifySlot.allCases

    static func symbol(_ slot: NotifySlot) -> String {
        switch slot {
        case .imsak: return TimeSlot.imsak.symbol
        case .gunes: return TimeSlot.gunes.symbol
        case .ogle: return TimeSlot.ogle.symbol
        case .ikindi: return TimeSlot.ikindi.symbol
        case .aksam: return TimeSlot.aksam.symbol
        case .yatsi: return TimeSlot.yatsi.symbol
        }
    }
}

enum NotificationPreferenceChoices {
    static let all: [Int?] = NotificationPreference.choices
    static func label(_ m: Int?) -> String { NotificationPreference.label(m) }
}
