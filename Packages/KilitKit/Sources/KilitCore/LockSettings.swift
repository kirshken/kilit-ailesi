import Foundation

/// Kullanıcının kilit tercihleri. Uygulama ve eklentiler aynı ayarları paylaşır.
public struct LockSettings: Codable, Hashable, Sendable {
    /// Kilitlenecek vakitler.
    public var enabledPrayers: Set<Prayer>
    /// Vakit girdikten kaç dakika sonra kilit başlasın (ezan okunurken değil, biraz sonra).
    public var delayMinutes: Int
    /// Kilit en fazla kaç dakika sürsün. Vakit daha erken biterse vakitle biter.
    public var maxLockMinutes: Int
    /// Özel hal, yolculuk veya hastalık için kilitleri bu ana kadar duraklat.
    public var pausedUntil: Date?
    /// Katı mod: acil açma hakkı daha az, bekleme daha uzun.
    public var strictMode: Bool

    public init(
        enabledPrayers: Set<Prayer> = Set(Prayer.allCases),
        delayMinutes: Int = 0,
        maxLockMinutes: Int = 45,
        pausedUntil: Date? = nil,
        strictMode: Bool = false
    ) {
        self.enabledPrayers = enabledPrayers
        self.delayMinutes = max(0, delayMinutes)
        self.maxLockMinutes = max(LockPlanner.minimumMinutes, maxLockMinutes)
        self.pausedUntil = pausedUntil
        self.strictMode = strictMode
    }

    public func isPaused(at date: Date) -> Bool {
        guard let pausedUntil else { return false }
        return date < pausedUntil
    }

    public static let storageKey = "kilit.settings"
}
