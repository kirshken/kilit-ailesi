import Foundation

/// Vakit kaynağı. Asıl kaynak Diyanet'in vakit servisi olmalı; uygulama ayın
/// vakitlerini indirip cihazda saklar, çevrimdışı da çalışır.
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

/// İndirilmiş vakitleri JSON olarak saklayan önbellek.
/// Diyanet istemcisi bu önbelleği doldurur; uygulama ve eklentiler buradan okur.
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

extension PrayerTimeCache: PrayerTimeProvider {
    public func prayerTimes(for days: [DayKey]) async throws -> [DailyPrayerTimes] {
        let wanted = Set(days)
        return all().filter { wanted.contains($0.day) }
    }
}
