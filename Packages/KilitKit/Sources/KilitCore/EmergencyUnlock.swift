import Foundation

/// Acil durumda kilidi açma kuralı: günde sınırlı hak ve kısa bir bekleme.
/// Amaç kullanıcıyı engellemek değil, düşünmesi için birkaç saniye vermek.
public struct EmergencyUnlockPolicy: Codable, Hashable, Sendable {
    public var maxPerDay: Int
    public var waitSeconds: Int

    public init(maxPerDay: Int, waitSeconds: Int) {
        self.maxPerDay = max(0, maxPerDay)
        self.waitSeconds = max(0, waitSeconds)
    }

    public static let normal = EmergencyUnlockPolicy(maxPerDay: 3, waitSeconds: 10)
    public static let strict = EmergencyUnlockPolicy(maxPerDay: 1, waitSeconds: 30)

    public static func forSettings(_ settings: LockSettings) -> EmergencyUnlockPolicy {
        settings.strictMode ? .strict : .normal
    }

    public func remaining(history: [Date], now: Date, calendar: Calendar) -> Int {
        let today = DayKey(now, calendar: calendar)
        let usedToday = history.filter { DayKey($0, calendar: calendar) == today }.count
        return max(0, maxPerDay - usedToday)
    }

    public func canUnlock(history: [Date], now: Date, calendar: Calendar) -> Bool {
        remaining(history: history, now: now, calendar: calendar) > 0
    }

    public static let historyKey = "kilit.emergencyHistory"
}

/// Kilit ekranında başlatılmış acil açma isteği.
public struct EmergencyRequest: Codable, Hashable, Sendable {
    public let date: Date
    /// İsteğin yapıldığı kilit; başka bir vaktin kilidine taşınmaz.
    public let activityName: String?

    /// Bekleme bittikten sonra istek bu kadar süre geçerli kalır.
    public static let validity: TimeInterval = 5 * 60
    public static let storageKey = "kilit.emergencyRequest"
}

/// Acil açmanın kilit ekranındaki aşaması.
public enum EmergencyStage: Hashable, Sendable {
    /// Henüz istenmedi.
    case idle
    /// İstendi; açmak için kalan saniye.
    case waiting(seconds: Int)
    /// Bekleme bitti, açılabilir.
    case ready
    /// Bugünkü hak bitti.
    case exhausted
}
