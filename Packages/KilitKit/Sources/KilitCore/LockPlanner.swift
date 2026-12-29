import Foundation

/// Bir vakit için kilit penceresi: kilit `start` anında başlar, en geç `end` anında kalkar.
/// Kullanıcı "Kıldım" deyince daha erken kalkar.
public struct LockWindow: Codable, Hashable, Sendable {
    public let prayer: Prayer
    public let day: DayKey
    public let start: Date
    public let end: Date

    public init(prayer: Prayer, day: DayKey, start: Date, end: Date) {
        self.prayer = prayer
        self.day = day
        self.start = start
        self.end = end
    }

    /// Ekran Süresi izleyicisine verilen benzersiz ad. Eklenti bu addan vakti ve günü okur.
    public var activityName: String { "kilit.\(prayer.rawValue).\(day.description)" }

    public func contains(_ date: Date) -> Bool { date >= start && date < end }

    /// `activityName` metninden vakti ve günü geri çıkarır.
    public static func parse(activityName: String) -> (prayer: Prayer, day: DayKey)? {
        let parts = activityName.split(separator: ".")
        guard parts.count == 3, parts[0] == "kilit",
              let prayer = Prayer(rawValue: String(parts[1])) else { return nil }
        let d = parts[2].split(separator: "-").compactMap { Int($0) }
        guard d.count == 3 else { return nil }
        return (prayer, DayKey(year: d[0], month: d[1], day: d[2]))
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
        limit: Int = LockPlanner.defaultLimit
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

        result.sort { $0.start < $1.start }
        // Erken başlayan kilit bir önceki vaktin kilidiyle çakışmasın: önceki, sonraki başlayınca biter.
        for i in result.indices.dropLast() where result[i].end > result[i + 1].start {
            let w = result[i]
            result[i] = LockWindow(prayer: w.prayer, day: w.day, start: w.start, end: result[i + 1].start)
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
        now: Date
    ) -> LockWindow? {
        windows(from: days, settings: settings, now: now, limit: Int.max).first { $0.contains(now) }
    }
}
