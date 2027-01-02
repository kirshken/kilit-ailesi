import Foundation

/// Kilidin türü: namaz vakti ya da Ramazan'da aile için iftar sofrası.
public enum LockKind: String, Codable, Hashable, Sendable {
    case prayer
    /// İftar sofrası kilidi. "Kıldım" ile açılmaz; sofra vakti bitince kalkar.
    case iftarTable
}

/// Bir vakit için kilit penceresi: kilit `start` anında başlar, en geç `end` anında kalkar.
/// Kullanıcı "Kıldım" deyince daha erken kalkar.
public struct LockWindow: Codable, Hashable, Sendable {
    public let prayer: Prayer
    public let day: DayKey
    public let start: Date
    public let end: Date
    public let kind: LockKind

    public init(prayer: Prayer, day: DayKey, start: Date, end: Date, kind: LockKind = .prayer) {
        self.prayer = prayer
        self.day = day
        self.start = start
        self.end = end
        self.kind = kind
    }

    private enum CodingKeys: String, CodingKey { case prayer, day, start, end, kind }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        prayer = try c.decode(Prayer.self, forKey: .prayer)
        day = try c.decode(DayKey.self, forKey: .day)
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decode(Date.self, forKey: .end)
        kind = try c.decodeIfPresent(LockKind.self, forKey: .kind) ?? .prayer
    }

    /// Ekran Süresi izleyicisine verilen benzersiz ad. Eklenti bu addan vakti ve günü okur.
    /// İftar sofrası kilidi "kilit.iftar.<gün>" adını alır.
    public var activityName: String {
        switch kind {
        case .prayer: return "kilit.\(prayer.rawValue).\(day.description)"
        case .iftarTable: return "kilit.\(Self.iftarName).\(day.description)"
        }
    }

    static let iftarName = "iftar"

    public func contains(_ date: Date) -> Bool { date >= start && date < end }

    /// `activityName` metninden vakti ve günü geri çıkarır. İftar sofrası kilidi akşam vakti sayılır.
    public static func parse(activityName: String) -> (prayer: Prayer, day: DayKey)? {
        parseWithKind(activityName: activityName).map { ($0.prayer, $0.day) }
    }

    /// `activityName` metninden vakti, günü ve kilit türünü geri çıkarır.
    public static func parseWithKind(activityName: String) -> (prayer: Prayer, day: DayKey, kind: LockKind)? {
        let parts = activityName.split(separator: ".")
        guard parts.count == 3, parts[0] == "kilit" else { return nil }
        let prayer: Prayer
        let kind: LockKind
        if parts[1] == Substring(iftarName) {
            prayer = .aksam
            kind = .iftarTable
        } else if let p = Prayer(rawValue: String(parts[1])) {
            prayer = p
            kind = .prayer
        } else {
            return nil
        }
        let d = parts[2].split(separator: "-").compactMap { Int($0) }
        guard d.count == 3 else { return nil }
        return (prayer, DayKey(year: d[0], month: d[1], day: d[2]), kind)
    }
}

/// Vakitlerden kilit pencerelerini üretir.
public struct LockPlanner: Sendable {
    /// Ekran Süresi'nin aynı anda izleyebildiği etkinlik sayısı sınırlıdır.
    /// Bu yüzden önümüzdeki birkaç pencere planlanır, uygulama açıldıkça yenilenir.
    public static let defaultLimit = 10

    /// Ekran Süresi 15 dakikadan kısa izleme aralıklarını kabul etmez.
    public static let minimumMinutes = 15

    public init() {}

    /// Verilen günlerin vakitlerinden, `now` anından sonra biten pencereleri sırayla döndürür.
    /// Duraklatma süresi içinde başlayan pencereler atlanır.
    public func windows(
        from days: [DailyPrayerTimes],
        settings: LockSettings,
        now: Date,
        limit: Int = LockPlanner.defaultLimit,
        iftar: IftarTableSettings? = nil
    ) -> [LockWindow] {
        let sorted = days.sorted { $0.day < $1.day }
        var result: [LockWindow] = []
        let duration = max(settings.maxLockMinutes, LockSettings.minimumDuration(delay: settings.delayMinutes))

        for (index, today) in sorted.enumerated() {
            let next = index + 1 < sorted.count ? sorted[index + 1] : nil
            for prayer in Prayer.allCases where settings.enabledPrayers.contains(prayer) {
                guard let vakitEnd = today.end(of: prayer, nextDay: next) else { continue }
                let start = today.start(of: prayer).addingTimeInterval(TimeInterval(settings.delayMinutes * 60))
                let capped = start.addingTimeInterval(TimeInterval(duration * 60))
                let end = min(vakitEnd, capped)
                guard end.timeIntervalSince(start) >= TimeInterval(LockPlanner.minimumMinutes * 60),
                      end > now else { continue }
                if settings.isPaused(at: start) { continue }
                result.append(LockWindow(prayer: prayer, day: today.day, start: start, end: end))
            }
        }

        if let iftar, iftar.isEnabled {
            applyIftarTable(iftar, days: sorted, settings: settings, to: &result)
        }

        result.sort { $0.start < $1.start }
        // Erken başlayan kilit bir önceki vaktin kilidiyle çakışmasın: önceki, sonraki başlayınca biter.
        for i in result.indices.dropLast() where result[i].end > result[i + 1].start {
            let w = result[i]
            result[i] = LockWindow(prayer: w.prayer, day: w.day, start: w.start, end: result[i + 1].start, kind: w.kind)
        }
        result.removeAll {
            $0.end <= now || $0.end.timeIntervalSince($0.start) < TimeInterval(LockPlanner.minimumMinutes * 60)
        }
        return Array(result.prefix(max(0, limit)))
    }

    /// Şu an içinde bulunulan pencere (varsa).
    public func activeWindow(
        from days: [DailyPrayerTimes],
        settings: LockSettings,
        now: Date,
        iftar: IftarTableSettings? = nil
    ) -> LockWindow? {
        windows(from: days, settings: settings, now: now, limit: Int.max, iftar: iftar).first { $0.contains(now) }
    }

    /// Ramazan günlerinde akşam kilidinin yerine iftar sofrası kilidini koyar.
    /// Sofra kilidi iftardan `minutesBefore` dakika önce başlar, `minutesAfter` dakika sonra biter
    /// (en geç yatsıda). Akşam namazı kilidi daha uzun sürecekse sofra kilidi onunla biter.
    private func applyIftarTable(_ iftar: IftarTableSettings, days: [DailyPrayerTimes],
                                 settings: LockSettings, to result: inout [LockWindow]) {
        for today in days where RamadanCalendar.isRamadan(today.day) {
            let start = today.aksam.addingTimeInterval(TimeInterval(-iftar.minutesBefore * 60))
            var end = min(today.aksam.addingTimeInterval(TimeInterval(iftar.minutesAfter * 60)), today.yatsi)
            let index = result.firstIndex { $0.prayer == .aksam && $0.day == today.day && $0.kind == .prayer }
            if let index { end = max(end, result[index].end) }
            guard end.timeIntervalSince(start) >= TimeInterval(LockPlanner.minimumMinutes * 60),
                  !settings.isPaused(at: start) else { continue }
            if let index { result.remove(at: index) }
            result.append(LockWindow(prayer: .aksam, day: today.day, start: start, end: end, kind: .iftarTable))
        }
    }
}
