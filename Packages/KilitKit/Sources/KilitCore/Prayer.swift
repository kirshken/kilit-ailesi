import Foundation

/// Kilitlenebilen beş vakit.
public enum Prayer: String, CaseIterable, Codable, Hashable, Sendable {
    case sabah, ogle, ikindi, aksam, yatsi

    /// Kullanıcıya gösterilen Türkçe ad.
    public var displayName: String {
        switch self {
        case .sabah: return L("Sabah")
        case .ogle: return L("Öğle")
        case .ikindi: return L("İkindi")
        case .aksam: return L("Akşam")
        case .yatsi: return L("Yatsı")
        }
    }
}

/// Bir günün vakitleri. `imsak` sabah vaktinin başlangıcıdır.
/// Tarihler mutlak zamandır (Date); saat dilimi dönüşümü veriyi üreten tarafta yapılır.
public struct DailyPrayerTimes: Codable, Hashable, Sendable {
    public let day: DayKey
    public let imsak: Date
    public let gunes: Date
    public let ogle: Date
    public let ikindi: Date
    public let aksam: Date
    public let yatsi: Date

    public init(day: DayKey, imsak: Date, gunes: Date, ogle: Date, ikindi: Date, aksam: Date, yatsi: Date) {
        self.day = day
        self.imsak = imsak
        self.gunes = gunes
        self.ogle = ogle
        self.ikindi = ikindi
        self.aksam = aksam
        self.yatsi = yatsi
    }

    /// Vaktin başladığı an.
    public func start(of prayer: Prayer) -> Date {
        switch prayer {
        case .sabah: return imsak
        case .ogle: return ogle
        case .ikindi: return ikindi
        case .aksam: return aksam
        case .yatsi: return yatsi
        }
    }

    /// Vaktin bittiği an. Sabah güneşle, yatsı ertesi günün imsakıyla biter.
    /// Ertesi gün bilinmiyorsa yatsı için `nil` döner.
    public func end(of prayer: Prayer, nextDay: DailyPrayerTimes?) -> Date? {
        switch prayer {
        case .sabah: return gunes
        case .ogle: return ikindi
        case .ikindi: return aksam
        case .aksam: return yatsi
        case .yatsi: return nextDay?.imsak
        }
    }
}

/// Saat diliminden bağımsız gün anahtarı (yıl-ay-gün).
public struct DayKey: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 0, month: c.month ?? 0, day: c.day ?? 0)
    }

    /// Bu günün başlangıç anı (verilen takvimin saat diliminde).
    public func startDate(calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    /// `days` gün sonrası (negatifse öncesi).
    public func adding(days: Int, calendar: Calendar) -> DayKey? {
        guard let start = startDate(calendar: calendar),
              let moved = calendar.date(byAdding: .day, value: days, to: start) else { return nil }
        return DayKey(moved, calendar: calendar)
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}
