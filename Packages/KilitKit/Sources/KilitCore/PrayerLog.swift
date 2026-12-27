import Foundation

/// Kılındı olarak işaretlenen vakitlerin kaydı. Sadece cihazda tutulur:
/// namaz geçmişi KVKK'da özel nitelikli (din) veri sayılabilir.
public struct PrayerLog: Codable, Hashable, Sendable {
    public private(set) var completed: [DayKey: Set<Prayer>]

    public init(completed: [DayKey: Set<Prayer>] = [:]) {
        self.completed = completed
    }

    public mutating func markCompleted(_ prayer: Prayer, on day: DayKey) {
        completed[day, default: []].insert(prayer)
    }

    public mutating func unmark(_ prayer: Prayer, on day: DayKey) {
        completed[day]?.remove(prayer)
        if completed[day]?.isEmpty == true { completed[day] = nil }
    }

    public func isCompleted(_ prayer: Prayer, on day: DayKey) -> Bool {
        completed[day]?.contains(prayer) ?? false
    }

    public static let storageKey = "kilit.prayerLog"
}

/// Affedici seri hesabı.
///
/// Kural: Tüm açık vakitleri kılınan gün seriyi sürdürür. Tek vakit kaçırılan bir gün,
/// son 7 gün içinde bu hak kullanılmadıysa seriyi bozmaz ("telafi hakkı").
/// Bugün henüz bitmediği için eksikse seriyi bozmaz, tamamsa seriye eklenir.
public struct StreakCalculator: Sendable {
    public var graceWindowDays: Int

    public init(graceWindowDays: Int = 7) {
        self.graceWindowDays = graceWindowDays
    }

    public func currentStreak(
        log: PrayerLog,
        enabled: Set<Prayer>,
        today: DayKey,
        calendar: Calendar,
        maxDays: Int = 3650
    ) -> Int {
        guard !enabled.isEmpty else { return 0 }
        var streak = 0
        var lastGraceOffset: Int? = nil

        // Bugün: tamamsa say, değilse atla (seriyi bozmaz).
        if enabled.isSubset(of: log.completed[today] ?? []) { streak += 1 }

        var offset = 1
        while offset <= maxDays {
            guard let day = today.adding(days: -offset, calendar: calendar) else { break }
            let missed = enabled.subtracting(log.completed[day] ?? [])
            if missed.isEmpty {
                streak += 1
            } else if missed.count == 1,
                      lastGraceOffset.map({ offset - $0 >= graceWindowDays }) ?? true {
                streak += 1
                lastGraceOffset = offset
            } else {
                break
            }
            offset += 1
        }
        return streak
    }
}
