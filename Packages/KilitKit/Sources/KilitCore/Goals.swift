import Foundation

/// Kullanıcının kendine koyduğu hedef.
public struct Goal: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case hatim, kaza, zikir, weeklyFast, ramadanFast, teravih, custom
    }

    /// Hatmin yetişeceği zaman.
    public enum HatimTarget: String, Codable, CaseIterable, Sendable { case bayram, kadir, month }

    public let id: String
    public let kind: Kind
    /// Kaza ve zikirde günlük sayı.
    public var amount: Int
    public var hatimTarget: HatimTarget
    /// Kendi hedefinin metni.
    public var text: String

    public init(id: String = UUID().uuidString, kind: Kind, amount: Int = 0, hatimTarget: HatimTarget = .bayram, text: String = "") {
        self.id = id
        self.kind = kind
        self.amount = amount
        self.hatimTarget = hatimTarget
        self.text = text
    }

    /// Gün içinde uygulamada kendiliğinden sayılan hedefler.
    public var isCounted: Bool { kind == .hatim || kind == .kaza || kind == .zikir }

    public static let kazaChoices = [1, 2, 5, 10]
    public static let zikirChoices = [33, 100, 300, 500, 1000]
}

/// Hedefler, günlük sayılar ve elle konan işaretler. Yalnızca cihazda.
public struct GoalBook: Codable, Hashable, Sendable {
    public private(set) var goals: [Goal]
    private var counts: [DayKey: [Goal.Kind: Int]]
    private var ticks: [DayKey: Set<String>]

    public init(goals: [Goal] = []) {
        self.goals = goals
        counts = [:]
        ticks = [:]
    }

    public static let storageKey = "kilit.hedefler"
    /// Bu kadar günden eski sayılar atılır.
    static let keptDays = 60

    /// Aynı türden hedef bir kez eklenir; kendi hedefleri sınırsızdır.
    public mutating func add(_ goal: Goal) {
        guard goal.kind == .custom || !goals.contains(where: { $0.kind == goal.kind }) else { return }
        goals.append(goal)
    }

    public mutating func update(_ goal: Goal) {
        guard let i = goals.firstIndex(where: { $0.id == goal.id }) else { return }
        goals[i] = goal
    }

    public mutating func remove(_ id: String) { goals.removeAll { $0.id == id } }

    public func count(_ kind: Goal.Kind, on day: DayKey) -> Int { counts[day]?[kind] ?? 0 }

    /// Günün sayısına ekler (geri almada eksi değer). Sıfırın altına inmez.
    public mutating func record(_ kind: Goal.Kind, _ amount: Int, on day: DayKey) {
        counts[day, default: [:]][kind] = max(0, count(kind, on: day) + amount)
        if counts.count > Self.keptDays { counts = counts.filter { $0.key > counts.keys.sorted()[counts.count - Self.keptDays - 1] } }
    }

    public func isTicked(_ id: String, on day: DayKey) -> Bool { ticks[day]?.contains(id) ?? false }

    public mutating func toggle(_ id: String, on day: DayKey) {
        if isTicked(id, on: day) { ticks[day]?.remove(id) } else { ticks[day, default: []].insert(id) }
        if ticks.count > Self.keptDays { ticks = ticks.filter { $0.key > ticks.keys.sorted()[ticks.count - Self.keptDays - 1] } }
    }
}

/// Hatmi yetiştirmek için günde kaç sayfa.
public enum HatimPace {
    /// `page`: kaldığı sayfa. `readToday`: bugün okunanlar; hedef gün içinde okudukça değişmesin diye geri eklenir.
    /// `days`: bugün dahil kalan gün.
    public static func pagesPerDay(page: Int, readToday: Int, days: Int) -> Int {
        let left = min(Mushaf.pageCount, Mushaf.pageCount - page + 1 + readToday)
        let d = max(1, days)
        return max(1, (left + d - 1) / d)
    }

    /// Bugün dahil hedefe kalan gün. Ramazan günleri `ramadan` ile verilir.
    public static func days(until target: Goal.HatimTarget, today: DayKey, ramadan: [DayKey], calendar: Calendar) -> Int {
        let end: DayKey?
        switch target {
        case .month: return 30
        case .bayram: end = ramadan.last
        case .kadir: end = RamadanCalendar.kadirEvening(in: ramadan).flatMap { $0 >= today ? $0 : ramadan.last }
        }
        guard let a = today.startDate(calendar: calendar), let b = end?.startDate(calendar: calendar) else { return 30 }
        return max(1, (calendar.dateComponents([.day], from: a, to: b).day ?? 29) + 1)
    }
}

/// Üç ayların (Recep, Şaban, Ramazan) günleri.
public enum ThreeMonths {
    public struct Month: Hashable, Sendable {
        public let hijriMonth: Int
        public let days: [DayKey]
    }

    /// Verilen Ramazan'ın üç ayı.
    public static func months(before ramadan: [DayKey], calendar: Calendar) -> [Month] {
        guard let first = ramadan.first else { return [] }
        var days: [Int: [DayKey]] = [9: ramadan]
        for back in 1...62 {
            guard let day = first.adding(days: -back, calendar: calendar), let month = HijriDate(day)?.month, month == 7 || month == 8 else { break }
            days[month, default: []].insert(day, at: 0)
        }
        return [7, 8, 9].compactMap { m in days[m].map { Month(hijriMonth: m, days: $0) } }
    }
}
