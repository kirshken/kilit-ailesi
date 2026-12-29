import Foundation
import KilitCore

/// Uygulama ve eklentilerin ortak ayarları.
/// Yayından önce kendi Apple ekip kimliğinize göre değiştirin (README'ye bakın).
enum AppConfig {
    static let appGroup = "group.com.saglam.namazkilidi"

    /// Kilit özelliği açık mı. "NamazKilidiLite" hedefi `KILITSIZ` ile derlenir:
    /// Ekran Süresi izni gelmeden App Store'a çıkabilecek, kilitsiz ilk sürüm.
    #if KILITSIZ
    static let lockFeatureEnabled = false
    #else
    static let lockFeatureEnabled = true
    #endif

    static func makeState() -> KilitState {
        let store: KeyValueStore = UserDefaultsStore(suiteName: appGroup) ?? UserDefaultsStore(defaults: .standard)
        return KilitState(store: store)
    }

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }
}
