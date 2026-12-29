import Foundation

/// Kullanıcının kilit tercihleri. Uygulama ve eklentiler aynı ayarları paylaşır.
public struct LockSettings: Codable, Hashable, Sendable {
    /// Kilitlenecek vakitler.
    public var enabledPrayers: Set<Prayer>
    /// Kilit vakitten kaç dakika sonra başlasın. Negatif değer vakitten önce başlatır (-15 = 15 dk önce).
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
        self.delayMinutes = min(max(delayMinutes, Self.delayRange.lowerBound), Self.delayRange.upperBound)
        self.maxLockMinutes = max(Self.minimumDuration(delay: self.delayMinutes), maxLockMinutes)
        self.pausedUntil = pausedUntil
        self.strictMode = strictMode
    }

    /// Başlangıcın vakte göre alabileceği değerler (dakika).
    public static let delayRange = -120...60
    /// Bitişin vakte göre en geç değeri (dakika). Vakit daha erken çıkarsa kilit vakitle biter.
    public static let latestEndMinutes = 60

    /// Verilen başlangıç için en kısa kilit süresi. Erken başlayan kilit de vakit girdikten
    /// sonra en az 15 dakika sürer; yoksa namaz vaktinden önce açılırdı.
    public static func minimumDuration(delay: Int) -> Int {
        LockPlanner.minimumMinutes + max(0, -delay)
    }

    /// Kilit vakitten kaç dakika önce başlar.
    public var minutesBefore: Int { max(0, -delayMinutes) }
    /// Kilit vakitten kaç dakika sonra biter.
    public var minutesAfter: Int { delayMinutes + maxLockMinutes }

    /// "Kilit vakitten 10 dk önce başlar, 30 dk sonra biter."
    public var rangeText: String {
        minutesBefore == 0
            ? "Kilit vakitle başlar, \(minutesAfter) dk sonra biter."
            : "Kilit vakitten \(minutesBefore) dk önce başlar, vakitten \(minutesAfter) dk sonra biter."
    }

    /// Ekranda seçilebilen aralık değerleri. Kilit vakitten en fazla 2 saat önce başlar.
    public static let beforeChoices = [0, 5, 10, 15, 20, 30, 45, 60, 90, 120]
    public static let afterChoices = [15, 20, 30, 45, 60]

    /// Kilidi "vakitten `before` dk önce, `after` dk sonra" aralığına ayarlar.
    public mutating func setRange(before: Int, after: Int) {
        let start = min(max(0, before), -Self.delayRange.lowerBound)
        let end = min(max(LockPlanner.minimumMinutes, after), Self.latestEndMinutes)
        delayMinutes = -start
        maxLockMinutes = start + end
    }

    /// Eski sürümlerde kaydedilmiş uzun aralıkları bugünkü sınırlara indirir.
    /// Vakitten sonra başlayan eski kilitler vakitle başlar, bitişleri korunur.
    public var withinLimits: LockSettings {
        var copy = self
        copy.setRange(before: minutesBefore, after: minutesAfter)
        return copy
    }

    public func isPaused(at date: Date) -> Bool {
        guard let pausedUntil else { return false }
        return date < pausedUntil
    }

    public static let storageKey = "kilit.settings"
}
