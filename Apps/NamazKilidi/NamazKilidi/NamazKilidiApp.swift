import KilitCore
import SwiftUI
import KilitDesign

@main
struct NamazKilidiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model: AppModel
    @StateObject private var family: FamilyStore
    @StateObject private var quran = QuranStore()
    @StateObject private var recitation = RecitationPlayer()
    @StateObject private var weather = WeatherModel()
    @StateObject private var age = AgeGate()

    init() {
        // Eski sürümlerin yaş sorusundan kalan kayıt; artık sorulmuyor.
        UserDefaults.standard.removeObject(forKey: "kilit.ageGate")
        // @AppStorage noktalı anahtardaki değişiklikleri ekrana yansıtmıyor; eski kayıtlar noktasız adlara taşınır.
        for (old, new) in [("kilit.kuran.fontSize", "kuranYaziBoyu"), ("kilit.kuran.verseList", "kuranAyetListesi"),
                           ("kilit.kuran.showAllMeal", "kuranTumMealler"), ("kilit.kuran.place", "kuranYer")] {
            guard let value = UserDefaults.standard.object(forKey: old) else { continue }
            UserDefaults.standard.set(value, forKey: new)
            UserDefaults.standard.removeObject(forKey: old)
        }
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
                .environmentObject(recitation)
                .environmentObject(weather)
                .environmentObject(age)
                .environment(\.kilitTheme, model.theme)
                .tint(model.theme.accent)
                .environment(\.locale, AppLanguage.locale)
                // Urduca nestâlik yazının harfleri satırdan taşar; satırlar birbirine değmesin.
                .environment(\.lineSpacing, AppLanguage.code == "ur" ? 9 : 0)
                .preferredColorScheme(model.appearance.colorScheme)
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
    @EnvironmentObject private var age: AgeGate
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = Tab.bugun
    @State private var welcomed = false

    enum Tab { case bugun, kuran, kible, hedef, kilit }

    var body: some View {
        Group {
            if age.isTooYoung {
                TooYoungView()
            } else if !model.hasCompletedOnboarding, !welcomed {
                WelcomeView { welcomed = true }
            } else if model.hasCompletedOnboarding {
                VStack(spacing: 0) {
                    TabView(selection: $tab) {
                        Group {
                            HomeView().tag(Tab.bugun)
                            QuranView().tag(Tab.kuran)
                            QiblaView(isActive: tab == .kible).tag(Tab.kible)
                            GoalsView().tag(Tab.hedef)
                            if AppConfig.lockFeatureEnabled { NavigationStack { LockTabView() }.tag(Tab.kilit) }
                        }
                        .toolbar(.hidden, for: .tabBar)
                    }
                    SkyTabBar(selection: $tab, items: [
                        .init(tab: .bugun, title: L("Bugün"), color: Sky.amber),
                        .init(tab: .kuran, title: L("Kur'an"), color: Sky.nightMark),
                        .init(tab: .kible, title: L("Kıble"), color: Sky.day),
                        .init(tab: .hedef, title: L("Hedef"), color: Sky.amber),
                    ] + (AppConfig.lockFeatureEnabled ? [.init(tab: .kilit, title: L("Kilit"), color: Sky.sunset)] : []))
                }
                // Arama klavyesi açılınca sekme çubuğu yukarı çıkmasın.
                .ignoresSafeArea(.keyboard, edges: .bottom)
            } else {
                OnboardingView()
            }
        }
        // Veriler silinince giriş yeniden karşılama ekranından başlasın.
        .onChange(of: model.hasCompletedOnboarding) { if !$0 { welcomed = false } }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                model.refresh()
                Task { await age.check() }
                if family.membership != nil { Task { await family.refresh() } }
            }
            if phase == .background { BackgroundRefresh.scheduleNext() }
        }
    }
}
