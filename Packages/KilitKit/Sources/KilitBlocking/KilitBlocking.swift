// Ekran Süresi (Family Controls, Managed Settings, Device Activity) sarmalayıcıları.
// Yalnızca iOS'ta derlenir; diğer platformlarda bu modül boş kalır.
#if os(iOS) && canImport(FamilyControls) && canImport(ManagedSettings) && canImport(DeviceActivity)
import Foundation
import FamilyControls
import ManagedSettings
import DeviceActivity
import KilitCore

/// Ekran Süresi izni. Kullanıcı kendi cihazı için izin verir (.individual).
public enum KilitAuthorization {
    @MainActor
    public static func request() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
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
}
#endif
