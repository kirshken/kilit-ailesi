import Foundation

/// Vakit kaynağı. Uygulama vakitleri cihazda hesaplar (`DiyanetCalculator`) ve
/// önbellekte saklar; eklentiler önbellekten okur, internet gerekmez.
public protocol PrayerTimeProvider: Sendable {
    /// Verilen günlerin vakitleri. Bilinmeyen günler sonuçta yer almaz.
    func prayerTimes(for days: [DayKey]) async throws -> [DailyPrayerTimes]
}

/// Bellekteki sabit vakitler: testler ve önizlemeler için.
public struct StaticPrayerTimeProvider: PrayerTimeProvider {
    private let byDay: [DayKey: DailyPrayerTimes]

    public init(_ times: [DailyPrayerTimes]) {
        var map: [DayKey: DailyPrayerTimes] = [:]
        for t in times { map[t.day] = t }
        self.byDay = map
    }

    public func prayerTimes(for days: [DayKey]) async throws -> [DailyPrayerTimes] {
        days.compactMap { byDay[$0] }
    }
}

/// Hesaplanmış vakitleri JSON olarak saklayan önbellek.
/// `PrayerTimeUpdater` doldurur; uygulama ve eklentiler buradan okur.
public final class PrayerTimeCache: @unchecked Sendable {
    private let store: KeyValueStore
    private let key: String
    private let lock = NSLock()

    public init(store: KeyValueStore, key: String = "kilit.prayerTimes") {
        self.store = store
        self.key = key
    }

    public func all() -> [DailyPrayerTimes] {
        lock.lock(); defer { lock.unlock() }
        return store.decode([DailyPrayerTimes].self, forKey: key) ?? []
    }

    /// Yeni günleri ekler, aynı günün eski kaydını değiştirir; `keepFrom` öncesini siler.
    public func merge(_ times: [DailyPrayerTimes], keepFrom: DayKey? = nil) {
        lock.lock(); defer { lock.unlock() }
        var map: [DayKey: DailyPrayerTimes] = [:]
        for t in store.decode([DailyPrayerTimes].self, forKey: key) ?? [] { map[t.day] = t }
        for t in times { map[t.day] = t }
        var result = map.values.sorted { $0.day < $1.day }
        if let keepFrom { result.removeAll { $0.day < keepFrom } }
        store.encode(result, forKey: key)
    }
}

extension PrayerTimeCache {
    /// Önbelleği tamamen verilen vakitlerle değiştirir (örneğin şehir değişince).
    public func replace(with times: [DailyPrayerTimes]) {
        lock.lock(); defer { lock.unlock() }
        store.encode(times.sorted { $0.day < $1.day }, forKey: key)
    }
}

/// Önbellekteki vakitleri güncel tutar: seçili yer için önümüzdeki günleri hesaplar.
/// Hem uygulama hem izleme eklentisi çağırır; iş hafiftir.
public struct PrayerTimeUpdater {
    public static let locationKey = "kilit.prayerTimes.location"

    public static let settingsKey = "kilit.prayerTimes.calculation"

    private let state: KilitState

    public init(state: KilitState) {
        self.state = state
    }

    /// Önbellekte bugünden itibaren en az `minimumDays` gün yoksa ya da yer değiştiyse
    /// `days` günü yeniden hesaplar. Güncel vakitleri döndürür.
    @discardableResult
    public func update(today: DayKey, calendar: Calendar, days: Int = 60, minimumDays: Int = 30) -> [DailyPrayerTimes] {
        let cache = PrayerTimeCache(store: state.store)
        let location = state.location
        let cachedLocation = state.store.decode(PrayerLocation.self, forKey: Self.locationKey)
        let settings = state.calculation
        let cachedSettings = state.store.decode(CalculationSettings.self, forKey: Self.settingsKey) ?? CalculationSettings()
        let cached = cache.all().filter { $0.day >= today }
        let lastNeeded = today.adding(days: minimumDays - 1, calendar: calendar) ?? today

        if cachedLocation == location, cachedSettings == settings, let last = cached.last?.day, last >= lastNeeded, cached.first?.day == today {
            return cached
        }
        let fresh = settings.calculator(for: location).times(from: today, days: days, at: location, calendar: calendar)
        cache.replace(with: fresh)
        state.store.encode(location, forKey: Self.locationKey)
        state.store.encode(settings, forKey: Self.settingsKey)
        return fresh
    }
}

extension PrayerTimeCache: PrayerTimeProvider {
    public func prayerTimes(for days: [DayKey]) async throws -> [DailyPrayerTimes] {
        let wanted = Set(days)
        return all().filter { wanted.contains($0.day) }
    }
}
