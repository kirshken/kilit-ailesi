import Foundation

/// Bir Ramazan günü için oruç durumu.
public enum FastState: String, Codable, Sendable, CaseIterable {
    case kept      // tuttum
    case missed    // tutamadım (kazaya eklenir)
    case excused   // özel hal, yolculuk, hastalık (kazaya eklenir, seriyi bozmaz)
}

/// Ramazan takibi: oruç ve teravih. Sadece cihazda.
public struct RamadanLog: Codable, Hashable, Sendable {
    public private(set) var fasts: [DayKey: FastState]
    public private(set) var teravih: Set<DayKey>
    /// Kaza sayacına eklenmiş günler (iki kez eklenmesin).
    public private(set) var addedToKaza: Set<DayKey>

    public init(fasts: [DayKey: FastState] = [:], teravih: Set<DayKey> = [], addedToKaza: Set<DayKey> = []) {
        self.fasts = fasts
        self.teravih = teravih
        self.addedToKaza = addedToKaza
    }

    public mutating func setFast(_ state: FastState?, on day: DayKey) { fasts[day] = state }

    public mutating func toggleTeravih(_ day: DayKey) {
        if teravih.contains(day) { teravih.remove(day) } else { teravih.insert(day) }
    }

    /// Kazaya eklenmemiş tutulamayan günler.
    public func pendingKaza(in days: [DayKey]) -> [DayKey] {
        days.filter { (fasts[$0] == .missed || fasts[$0] == .excused) && !addedToKaza.contains($0) }
    }

    /// Bekleyen günleri kaza orucu sayacına ekler ve kaç gün eklendiğini döndürür.
    @discardableResult
    public mutating func moveMissed(in days: [DayKey], to kaza: inout KazaLog) -> Int {
        let pending = pendingKaza(in: days)
        kaza.add(.oruc, pending.count)
        addedToKaza.formUnion(pending)
        return pending.count
    }

    public static let storageKey = "kilit.ramazan"
}

/// Ramazan ayının günleri ve özel geceleri.
public enum RamadanCalendar {
    /// `today` içinde ya da sonrasındaki ilk Ramazan'ın günleri (en çok 400 gün ileri bakar).
    public static func days(around today: DayKey, calendar: Calendar) -> [DayKey] {
        var result: [DayKey] = []
        // Ramazan'ın içindeysek başa dön.
        var start = today
        if HijriDate(today)?.month == 9 {
            for back in 1...31 {
                guard let d = today.adding(days: -back, calendar: calendar), HijriDate(d)?.month == 9 else { break }
                start = d
            }
        } else {
            for ahead in 1...400 {
                guard let d = today.adding(days: ahead, calendar: calendar) else { break }
                if HijriDate(d)?.month == 9 { start = d; break }
            }
        }
        var day = start
        while HijriDate(day)?.month == 9 {
            result.append(day)
            guard let next = day.adding(days: 1, calendar: calendar) else { break }
            day = next
        }
        return result
    }

    public static func isRamadan(_ day: DayKey) -> Bool { HijriDate(day)?.month == 9 }

    /// Kadir Gecesi: 26 Ramazan akşamı (27. gece).
    public static func kadirEvening(in days: [DayKey]) -> DayKey? { days.count >= 26 ? days[25] : nil }
}

/// Ramazan bildirimleri: sahur uyandırması ve Kadir Gecesi hatırlatması.
public struct RamadanNotificationSettings: Codable, Hashable, Sendable {
    /// İmsaktan kaç dakika önce uyandırılsın; `nil` kapalı.
    public var sahurMinutesBefore: Int?
    public var kadirReminder: Bool

    public init(sahurMinutesBefore: Int? = nil, kadirReminder: Bool = true) {
        self.sahurMinutesBefore = sahurMinutesBefore
        self.kadirReminder = kadirReminder
    }

    public static let storageKey = "kilit.ramazan.bildirim"
}

public struct RamadanNotificationPlanner: Sendable {
    public init() {}

    public func plan(times: [DailyPrayerTimes], settings: RamadanNotificationSettings, now: Date,
                     calendar: Calendar, limit: Int = 12) -> [PlannedNotification] {
        var result: [PlannedNotification] = []
        let sorted = times.sorted { $0.day < $1.day }
        let ramadanDays = sorted.filter { RamadanCalendar.isRamadan($0.day) }
        if let before = settings.sahurMinutesBefore {
            for t in ramadanDays {
                let at = t.imsak.addingTimeInterval(TimeInterval(-before * 60))
                guard at > now else { continue }
                result.append(PlannedNotification(id: "kilit.bildirim.ramazan.sahur.\(t.day)", date: at,
                                                  title: L("Sahur vakti"),
                                                  body: L("İmsaka \(before) dakika kaldı."), ezan: false))
                if result.count >= limit { return result }
            }
        }
        if settings.kadirReminder,
           let kadir = ramadanDays.first(where: { HijriDate($0.day)?.day == 26 }), kadir.aksam > now {
            result.append(PlannedNotification(id: "kilit.bildirim.ramazan.kadir.\(kadir.day)", date: kadir.aksam,
                                              title: L("Bu gece Kadir Gecesi"),
                                              body: L("Hayırlı ve bereketli bir gece dileriz."), ezan: false))
        }
        return Array(result.prefix(limit))
    }
}

/// Vakit ve Ramazan bildirimlerini birlikte planlar (iOS en fazla 64 bekleyen bildirim tutar).
public enum CombinedNotificationPlanner {
    public static func plan(times: [DailyPrayerTimes], prayer: NotificationSettings,
                            ramadan: RamadanNotificationSettings, now: Date, calendar: Calendar) -> [PlannedNotification] {
        let r = RamadanNotificationPlanner().plan(times: times, settings: ramadan, now: now, calendar: calendar, limit: 12)
        let p = NotificationPlanner().plan(times: times, settings: prayer, now: now,
                                           limit: NotificationPlanner.defaultLimit - r.count)
        return (p + r).sorted { $0.date < $1.date }
    }

    public static func wantsAny(prayer: NotificationSettings, ramadan: RamadanNotificationSettings) -> Bool {
        prayer.isAnyOn || ramadan.sahurMinutesBefore != nil || ramadan.kadirReminder
    }
}
