import SwiftUI
import KilitDesign

@main
struct NamazKilidiApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var quran = QuranStore()
    @StateObject private var weather = WeatherModel()
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(quran)
                .environmentObject(weather)
                .environment(\.kilitTheme, model.theme)
                .tint(model.theme.accent)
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
        case .system: return "Sistem"
        case .light: return "Açık"
        case .dark: return "Koyu"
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
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = Tab.vakitler

    enum Tab { case kuran, kible, vakitler, zikir, kaza }

    var body: some View {
        Group {
            if model.hasCompletedOnboarding {
                TabView(selection: $tab) {
                    QuranView()
                        .tabItem { Label("Kur'an", systemImage: "book") }
                        .tag(Tab.kuran)
                    QiblaView()
                        .tabItem { Label("Kıble", systemImage: "safari") }
                        .tag(Tab.kible)
                    HomeView()
                        .tabItem { Label("Vakitler", systemImage: "clock.fill") }
                        .tag(Tab.vakitler)
                    ZikirView()
                        .tabItem { Label("Zikir", image: "Tesbih") }
                        .tag(Tab.zikir)
                    KazaView()
                        .tabItem { Label("Kaza", systemImage: "checkmark.circle") }
                        .tag(Tab.kaza)
                }
            } else {
                OnboardingView()
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { model.refresh() }
            if phase == .background { BackgroundRefresh.scheduleNext() }
        }
    }
}
