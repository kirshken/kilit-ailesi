import Foundation

/// Widget'ın göstereceği bir günün ayeti. Kur'an metni uygulamanın kendi klasöründe
/// durduğu için uygulama, önümüzdeki günlerin ayetlerini ortak alana yazar.
public struct WidgetVerse: Codable, Hashable, Sendable {
    public let day: DayKey
    public let surah: Int
    public let number: Int
    public let arabic: String
    public let meal: String?

    public init(day: DayKey, surah: Int, number: Int, arabic: String, meal: String?) {
        self.day = day
        self.surah = surah
        self.number = number
        self.arabic = arabic
        self.meal = meal
    }
}

public enum WidgetKeys {
    public static let verses = "kilit.widget.ayet"
    /// Kilit özelliği bu sürümde var mı (kilitsiz sürüm `false` yazar).
    public static let lockFeature = "kilit.widget.kilitVar"
}

extension KilitState {
    public var widgetVerses: [WidgetVerse] {
        get { store.decode([WidgetVerse].self, forKey: WidgetKeys.verses) ?? [] }
        set { store.encode(newValue, forKey: WidgetKeys.verses) }
    }

    public var lockFeatureAvailable: Bool {
        get { store.decode(Bool.self, forKey: WidgetKeys.lockFeature) ?? true }
        set { store.encode(newValue, forKey: WidgetKeys.lockFeature) }
    }
}

/// Kilit durumu widget'ının bir anı.
public enum LockStatus: Hashable, Sendable {
    /// Hiçbir vakit için kilit açık değil.
    case off
    /// Kilitler bu ana kadar duraklatıldı.
    case paused(until: Date)
    /// Bu vaktin kilidi şu an sürüyor.
    case locked(Prayer, until: Date)
    /// Sıradaki kilit bu vakit için, bu anda başlar.
    case next(Prayer, at: Date)
}

public enum LockStatusTimeline {
    /// `windows` (LockPlanner'dan) için durumun değiştiği anlar, sırayla.
    public static func entries(windows: [LockWindow], settings: LockSettings, now: Date) -> [(date: Date, status: LockStatus)] {
        var result: [(date: Date, status: LockStatus)] = []
        func add(_ date: Date, _ status: LockStatus) {
            if let last = result.last, last.date >= date { result.removeLast() }
            result.append((date, status))
        }
        var cursor = now
        if settings.isPaused(at: now), let until = settings.pausedUntil {
            add(now, .paused(until: until))
            cursor = until
        }
        for window in windows.sorted(by: { $0.start < $1.start }) where window.end > cursor {
            if window.start > cursor {
                add(cursor, .next(window.prayer, at: window.start))
            }
            add(max(window.start, cursor), .locked(window.prayer, until: window.end))
            cursor = window.end
        }
        if result.isEmpty {
            add(now, .off)
        } else if case .locked = result[result.count - 1].status {
            // Son kilitten sonrası için plan yok; widget o anda yeniden yüklenir.
            add(cursor, .off)
        }
        return result
    }
}

/// Ramazan widget'ının durumu.
public enum RamadanCountdown: Hashable, Sendable {
    /// Ramazan'a kaç gün kaldığı ve ilk günü.
    case before(days: Int, first: DayKey)
    /// Oruç sürüyor; iftar bu anda.
    case iftar(at: Date, day: Int)
    /// Sahur vakti; imsak bu anda.
    case sahur(at: Date, day: Int)
    /// Son iftardan sonra, bayram gecesi.
    case eid

    /// `days` Ramazan'ın günleri, `times` bugün ve yarının vakitleri.
    public static func at(_ now: Date, today: DayKey, ramadanDays: [DayKey], times: [DailyPrayerTimes], calendar: Calendar) -> RamadanCountdown {
        guard let first = ramadanDays.first else { return .eid }
        guard let index = ramadanDays.firstIndex(of: today) else {
            if today < first {
                guard let from = today.startDate(calendar: calendar), let to = first.startDate(calendar: calendar) else { return .eid }
                let days = calendar.dateComponents([.day], from: from, to: to).day ?? 0
                return .before(days: max(0, days), first: first)
            }
            // Ramazan'ın ertesi günleri için takvim bir sonraki Ramazan'ı verir.
            return .eid
        }
        guard let t = times.first(where: { $0.day == today }) else { return .eid }
        if now < t.imsak { return .sahur(at: t.imsak, day: index + 1) }
        if now < t.aksam { return .iftar(at: t.aksam, day: index + 1) }
        if index + 1 < ramadanDays.count,
           let tomorrow = times.first(where: { $0.day == ramadanDays[index + 1] }) {
            return .sahur(at: tomorrow.imsak, day: index + 2)
        }
        return .eid
    }
}
