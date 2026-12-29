import KilitCore
import SwiftUI
import KilitDesign

@main
struct NamazKilidiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model: AppModel
    @StateObject private var family: FamilyStore
    @StateObject private var quran = QuranStore()
    @StateObject private var weather = WeatherModel()
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    init() {
        let model = AppModel()
        _model = StateObject(wrappedValue: model)
        _family = StateObject(wrappedValue: FamilyStore(model: model))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(family)
                .environmentObject(quran)
                .environmentObject(weather)
                .environment(\.kilitTheme, model.theme)
                .tint(model.theme.accent)
                .environment(\.locale, AppLanguage.locale)
                .preferredColorScheme(Appearance(rawValue: appearance)?.colorScheme)
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) { await BackgroundRefresh.run() }
    }
}

/// Görünüm tercihi: sistem, açık ya da koyu.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let storageKey = "kilit.appearance"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return L("Sistem")
        case .light: return L("Açık")
        case .dark: return L("Koyu")
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var family: FamilyStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = Tab.vakitler
    @AppStorage(AgeGate.storageKey) private var ageGate = AgeGate.Result.unknown.rawValue

    enum Tab { case vakitler, takip, kuran, kible, zikir }

    var body: some View {
        Group {
            if ageGate != AgeGate.Result.allowed.rawValue {
                AgeGateView()
            } else if model.hasCompletedOnboarding {
                TabView(selection: $tab) {
                    HomeView()
                        .tabItem { Label(L("Vakitler"), systemImage: "clock.fill") }
                        .tag(Tab.vakitler)
                    TrackingView()
                        .tabItem {
                            Label(AppConfig.lockFeatureEnabled ? L("Takip") : L("Kaza"),
                                  systemImage: AppConfig.lockFeatureEnabled ? "lock.shield" : "checkmark.circle")
                        }
                        .tag(Tab.takip)
                    QuranView()
                        .tabItem { Label(L("Kur'an"), systemImage: "book") }
                        .tag(Tab.kuran)
                    QiblaView()
                        .tabItem { Label(L("Kıble"), systemImage: "safari") }
                        .tag(Tab.kible)
                    ZikirView()
                        .tabItem { Label(L("Zikir"), image: "Tesbih") }
                        .tag(Tab.zikir)
                }
            } else {
                OnboardingView()
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                model.refresh()
                if family.membership != nil { Task { await family.refresh() } }
            }
            if phase == .background { BackgroundRefresh.scheduleNext() }
        }
    }
}
