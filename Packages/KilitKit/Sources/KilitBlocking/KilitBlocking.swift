// Ekran Süresi (Family Controls, Managed Settings, Device Activity) sarmalayıcıları.
// Yalnızca iOS'ta derlenir; diğer platformlarda bu modül boş kalır.
#if os(iOS) && canImport(FamilyControls) && canImport(ManagedSettings) && canImport(DeviceActivity)
import Foundation
import FamilyControls
import ManagedSettings
import DeviceActivity
import KilitCore

/// Ekran Süresi izni. Kullanıcı kendi cihazı için izin verir (.individual).
/// Aile modunda 13-17 yaş çocuğun telefonunda ebeveyn onayıyla `.child` izni alınır:
/// ebeveyn kendi Apple hesabıyla onaylar, çocuk izni ve uygulamayı tek başına kaldıramaz.
public enum KilitAuthorization {
    @MainActor
    public static func request() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
    }

    /// Çocuk telefonunda ebeveyn onayı ister. Çocuk hesabı Apple Aile Paylaşımı'nda olmalıdır.
    @MainActor
    public static func requestForChild() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .child)
    }

    /// Ekran Süresi iznini geri alır ("Verilerimi sil"). Çocuk izninde Apple ebeveyn onayı isteyebilir.
    @MainActor
    public static func revoke() async -> Bool {
        await withCheckedContinuation { continuation in
            AuthorizationCenter.shared.revokeAuthorization { result in
                switch result {
                case .success: continuation.resume(returning: true)
                case .failure: continuation.resume(returning: false)
                }
            }
        }
    }

    @MainActor
    public static var isApproved: Bool {
        AuthorizationCenter.shared.authorizationStatus == .approved
    }
}

/// Kullanıcının seçtiği uygulama ve kategoriler. Apple bunları şifreli belirteç olarak verir;
/// uygulama hangi uygulamaların seçildiğini göremez.
public final class SelectionStore {
    public static let key = "kilit.selection"
    private let store: KeyValueStore

    public init(store: KeyValueStore) {
        self.store = store
    }

    public func load() -> FamilyActivitySelection {
        store.decode(FamilyActivitySelection.self, forKey: Self.key) ?? FamilyActivitySelection()
    }

    public func save(_ selection: FamilyActivitySelection) {
        store.encode(selection, forKey: Self.key)
    }
}

extension ManagedSettingsStore.Name {
    public static let kilit = Self("kilit")
}

/// Kilit ekranını açıp kapatır.
public final class ShieldController {
    private let settingsStore = ManagedSettingsStore(named: .kilit)

    public init() {}

    public func shield(_ selection: FamilyActivitySelection) {
        let apps = selection.applicationTokens
        let categories = selection.categoryTokens
        let domains = selection.webDomainTokens
        settingsStore.shield.applications = apps.isEmpty ? nil : apps
        settingsStore.shield.applicationCategories = categories.isEmpty ? nil : .specific(categories)
        settingsStore.shield.webDomains = domains.isEmpty ? nil : domains
        settingsStore.shield.webDomainCategories = categories.isEmpty ? nil : .specific(categories)
    }

    public func clear() {
        settingsStore.clearAllSettings()
    }
}

/// Kilit pencerelerini Ekran Süresi izleyicisine kaydeder.
/// Vakitler her gün değiştiği için tekrarlamayan takvimler kullanılır ve uygulama
/// her açıldığında (ve arka planda) önümüzdeki pencereler yeniden kaydedilir.
public final class LockScheduler {
    private let center = DeviceActivityCenter()

    public init() {}

    public func schedule(_ windows: [LockWindow], calendar: Calendar = .current) throws {
        let ours = center.activities.filter { $0.rawValue.hasPrefix("kilit.") }
        if !ours.isEmpty { center.stopMonitoring(ours) }

        let components: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        for window in windows {
            let schedule = DeviceActivitySchedule(
                intervalStart: calendar.dateComponents(components, from: window.start),
                intervalEnd: calendar.dateComponents(components, from: window.end),
                repeats: false
            )
            try center.startMonitoring(DeviceActivityName(window.activityName), during: schedule)
        }
    }

    public func stopAll() {
        center.stopMonitoring()
    }

    /// Vakitleri tazeler ve önümüzdeki kilitleri yeniden kaydeder. Arka planda ve eklentide kullanılır.
    /// Ekran Süresi iznini çağıran denetler. Uygulama seçilmediyse dokunmaz.
    public static func planAhead(state: KilitState, calendar: Calendar) {
        guard state.hasCompletedOnboarding else { return }
        let selection = SelectionStore(store: state.store).load()
        guard !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty
                || !selection.webDomainTokens.isEmpty else { return }
        let now = Date()
        let times = PrayerTimeUpdater(state: state).update(today: DayKey(now, calendar: calendar), calendar: calendar)
        try? LockScheduler().schedule(state.plannedWindows(times: times, now: now), calendar: calendar)
    }
}
#endif
