import Foundation

/// Şu an devrede olan kilit. İzleme eklentisi yazar, kilit ekranı eklentisi okur.
public struct ActiveLock: Codable, Hashable, Sendable {
    public let prayer: Prayer
    public let day: DayKey
    public let activityName: String
    /// Eski kayıtlarda yoktur; yoksa namaz kilidi sayılır.
    private let kindValue: LockKind?

    public var kind: LockKind { kindValue ?? .prayer }

    public init(prayer: Prayer, day: DayKey, activityName: String, kind: LockKind = .prayer) {
        self.prayer = prayer
        self.day = day
        self.activityName = activityName
        self.kindValue = kind
    }

    private enum CodingKeys: String, CodingKey {
        case prayer, day, activityName
        case kindValue = "kind"
    }
}

/// Uygulama ile eklentilerin paylaştığı durum. Her şey App Group deposunda, cihazda kalır.
public final class KilitState {
    public let store: KeyValueStore

    public init(store: KeyValueStore) {
        self.store = store
    }

    public var settings: LockSettings {
        get { (store.decode(LockSettings.self, forKey: LockSettings.storageKey) ?? LockSettings()).withinLimits }
        set { store.encode(newValue, forKey: LockSettings.storageKey) }
    }

    public var log: PrayerLog {
        get { store.decode(PrayerLog.self, forKey: PrayerLog.storageKey) ?? PrayerLog() }
        set { store.encode(newValue, forKey: PrayerLog.storageKey) }
    }

    public var emergencyHistory: [Date] {
        get { store.decode([Date].self, forKey: EmergencyUnlockPolicy.historyKey) ?? [] }
        set { store.encode(newValue, forKey: EmergencyUnlockPolicy.historyKey) }
    }

    public var activeLock: ActiveLock? {
        get { store.decode(ActiveLock.self, forKey: "kilit.activeLock") }
        set { store.encode(newValue, forKey: "kilit.activeLock") }
    }

    /// Vakitlerin hesaplandığı yer. Seçilmediyse İstanbul.
    public var location: PrayerLocation {
        get { store.decode(PrayerLocation.self, forKey: PrayerLocation.storageKey) ?? .fallback }
        set { store.encode(newValue, forKey: PrayerLocation.storageKey) }
    }

    public var hasChosenLocation: Bool {
        store.decode(PrayerLocation.self, forKey: PrayerLocation.storageKey) != nil
    }

    public var calculation: CalculationSettings {
        get { store.decode(CalculationSettings.self, forKey: CalculationSettings.storageKey) ?? CalculationSettings() }
        set { store.encode(newValue, forKey: CalculationSettings.storageKey) }
    }

    /// Geçerli ayarlarla vakit hesaplayıcı.
    public var calculator: PrayerCalculator { calculation.calculator(for: location) }

    public var ramadan: RamadanLog {
        get { store.decode(RamadanLog.self, forKey: RamadanLog.storageKey) ?? RamadanLog() }
        set { store.encode(newValue, forKey: RamadanLog.storageKey) }
    }

    public var ramadanNotifications: RamadanNotificationSettings {
        get { store.decode(RamadanNotificationSettings.self, forKey: RamadanNotificationSettings.storageKey) ?? RamadanNotificationSettings() }
        set { store.encode(newValue, forKey: RamadanNotificationSettings.storageKey) }
    }

    public var notifications: NotificationSettings {
        get { store.decode(NotificationSettings.self, forKey: NotificationSettings.storageKey) ?? NotificationSettings() }
        set { store.encode(newValue, forKey: NotificationSettings.storageKey) }
    }

    public var kaza: KazaLog {
        get { store.decode(KazaLog.self, forKey: KazaLog.storageKey) ?? KazaLog() }
        set { store.encode(newValue, forKey: KazaLog.storageKey) }
    }

    public var goals: GoalBook {
        get { store.decode(GoalBook.self, forKey: GoalBook.storageKey) ?? GoalBook() }
        set { store.encode(newValue, forKey: GoalBook.storageKey) }
    }

    public var zikir: ZikirState {
        get { store.decode(ZikirState.self, forKey: ZikirState.storageKey) ?? ZikirState() }
        set { store.encode(newValue, forKey: ZikirState.storageKey) }
    }

    /// Renk seçimi. Kilit ekranı eklentisi de okur.
    public var theme: ThemeChoice {
        get { store.decode(ThemeChoice.self, forKey: ThemeChoice.storageKey) ?? ThemeChoice() }
        set { store.encode(newValue, forKey: ThemeChoice.storageKey) }
    }

    /// İftar sofrası kilidi (Ramazan'da, aileyle). Kapalıysa `isEnabled` false.
    public var iftarTable: IftarTableSettings {
        get { store.decode(IftarTableSettings.self, forKey: IftarTableSettings.storageKey) ?? IftarTableSettings() }
        set { store.encode(newValue, forKey: IftarTableSettings.storageKey) }
    }

    /// Aile modundaki yeriniz. Aileye katılmadıysanız `nil`.
    public var family: FamilyMembership? {
        get { store.decode(FamilyMembership.self, forKey: FamilyMembership.storageKey) }
        set { store.encode(newValue, forKey: FamilyMembership.storageKey) }
    }

    /// Ebeveynin bu telefon için en son uyguladığı kilit planı (yalnız çocuk rolünde).
    public var appliedChildPlan: ChildLockPlan? {
        get { store.decode(ChildLockPlan.self, forKey: ChildLockPlan.appliedKey) }
        set { store.encode(newValue, forKey: ChildLockPlan.appliedKey) }
    }

    /// Kilit ayarlarını ebeveyn mi yönetiyor.
    public var isManagedByParent: Bool { family?.role == .child && appliedChildPlan != nil }

    /// Ebeveynin planını uygular. Plan yeniyse ayarları değiştirir ve `true` döner.
    @discardableResult
    public func apply(childPlan plan: ChildLockPlan, iftar: IftarTableSettings?) -> Bool {
        var changed = false
        if appliedChildPlan.map({ plan.updatedAt > $0.updatedAt || plan.childKey != $0.childKey }) ?? true {
            // Seçilen uygulamalar ve acil açma geçmişi çocuğun telefonunda kalır; yalnız zamanlama ebeveynden gelir.
            settings = plan.settings
            appliedChildPlan = plan
            changed = true
        }
        if let iftar, iftar != iftarTable {
            iftarTable = iftar
            changed = true
        }
        return changed
    }

    /// Bu telefonda planlanacak kilit pencereleri (namaz ve varsa iftar sofrası).
    public func plannedWindows(times: [DailyPrayerTimes], now: Date, limit: Int = LockPlanner.defaultLimit) -> [LockWindow] {
        LockPlanner().windows(from: times, settings: settings, now: now, limit: limit, iftar: iftarTable)
    }

    /// Şu an içinde bulunulan kilit penceresi.
    public func activeWindow(times: [DailyPrayerTimes], now: Date) -> LockWindow? {
        LockPlanner().activeWindow(from: times, settings: settings, now: now, iftar: iftarTable)
    }

    /// "Verilerimi sil" için: bu depodaki bütün anahtarlar.
    public static let allKeys: [String] = [
        LockSettings.storageKey, PrayerLog.storageKey, EmergencyUnlockPolicy.historyKey, "kilit.activeLock",
        PrayerLocation.storageKey, CalculationSettings.storageKey, RamadanLog.storageKey,
        RamadanNotificationSettings.storageKey, NotificationSettings.storageKey, KazaLog.storageKey,
        ZikirState.storageKey, GoalBook.storageKey, ThemeChoice.storageKey, "kilit.onboarded", EmergencyRequest.storageKey,
        "kilit.emergencyUnlockedActivity", IftarTableSettings.storageKey, FamilyMembership.storageKey,
        ChildLockPlan.appliedKey, "kilit.selection", "kilit.prayerTimes", PrayerTimeUpdater.locationKey,
        PrayerTimeUpdater.settingsKey,
    ]

    /// Bu depodaki bütün uygulama verilerini siler.
    public func eraseAll() {
        for key in Self.allKeys { store.set(nil, forKey: key) }
    }

    public var hasCompletedOnboarding: Bool {
        get { store.decode(Bool.self, forKey: "kilit.onboarded") ?? false }
        set { store.encode(newValue, forKey: "kilit.onboarded") }
    }

    /// Kilidin ait olduğu vakit girdi mi. Kilit vakitten önce başlamışsa bir süre `false` olur.
    /// Vakit bilinmiyorsa girmiş sayılır ki kullanıcı kilitte kalmasın.
    public func hasPrayerStarted(_ lock: ActiveLock, now: Date) -> Bool {
        guard let times = PrayerTimeCache(store: store).all().first(where: { $0.day == lock.day }) else { return true }
        return now >= times.start(of: lock.prayer)
    }

    public func markCompleted(_ prayer: Prayer, on day: DayKey) {
        var current = log
        current.markCompleted(prayer, on: day)
        log = current
    }

    private var emergencyRequest: EmergencyRequest? {
        get { store.decode(EmergencyRequest.self, forKey: EmergencyRequest.storageKey) }
        set { store.encode(newValue, forKey: EmergencyRequest.storageKey) }
    }

    /// Acil açmayla açılan son kilit. Plan tazelenince aynı vakit yeniden kilitlenmesin diye saklanır.
    public private(set) var emergencyUnlockedActivity: String? {
        get { store.decode(String.self, forKey: "kilit.emergencyUnlockedActivity") }
        set { store.encode(newValue, forKey: "kilit.emergencyUnlockedActivity") }
    }

    public func emergencyRemaining(now: Date, calendar: Calendar) -> Int {
        EmergencyUnlockPolicy.forSettings(settings).remaining(history: emergencyHistory, now: now, calendar: calendar)
    }

    public func emergencyStage(now: Date, calendar: Calendar) -> EmergencyStage {
        guard emergencyRemaining(now: now, calendar: calendar) > 0 else { return .exhausted }
        guard let request = emergencyRequest, request.activityName == activeLock?.activityName else { return .idle }
        let wait = TimeInterval(EmergencyUnlockPolicy.forSettings(settings).waitSeconds)
        let elapsed = now.timeIntervalSince(request.date)
        // Eksi süre: saat geri alınmış; isteği yok say.
        guard elapsed >= 0, elapsed <= wait + EmergencyRequest.validity else { return .idle }
        return elapsed >= wait ? .ready : .waiting(seconds: Int((wait - elapsed).rounded(.up)))
    }

    /// Kilit ekranındaki acil düğmesi: ilk basışta beklemeyi başlatır, bekleme bitince hakkı
    /// kullanıp kilidi kaldırır. `true` dönerse kilit açılmalıdır.
    public func pressEmergency(now: Date, calendar: Calendar) -> Bool {
        switch emergencyStage(now: now, calendar: calendar) {
        case .exhausted, .waiting:
            return false
        case .idle:
            emergencyRequest = EmergencyRequest(date: now, activityName: activeLock?.activityName)
            return false
        case .ready:
            guard useEmergencyUnlock(now: now, calendar: calendar) else { return false }
            emergencyRequest = nil
            emergencyUnlockedActivity = activeLock?.activityName
            activeLock = nil
            return true
        }
    }

    /// Acil açma hakkı varsa kullanır ve `true` döner. 30 günden eski kayıtları temizler.
    public func useEmergencyUnlock(now: Date, calendar: Calendar) -> Bool {
        let policy = EmergencyUnlockPolicy.forSettings(settings)
        var history = emergencyHistory.filter { now.timeIntervalSince($0) < 30 * 24 * 3600 }
        guard policy.canUnlock(history: history, now: now, calendar: calendar) else {
            emergencyHistory = history
            return false
        }
        history.append(now)
        emergencyHistory = history
        return true
    }
}
