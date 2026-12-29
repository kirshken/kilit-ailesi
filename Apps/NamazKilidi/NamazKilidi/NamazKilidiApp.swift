import SwiftUI
import KilitDesign

@main
struct NamazKilidiApp: App {
    @StateObject private var model = AppModel()
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environment(\.kilitTheme, .namaz)
                .tint(KilitTheme.namaz.accent)
                .preferredColorScheme(Appearance(rawValue: appearance)?.colorScheme)
        }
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

    enum Tab { case vakitler, kible, gunler, kilit }

    var body: some View {
        Group {
            if model.hasCompletedOnboarding {
                TabView(selection: $tab) {
                    HomeView()
                        .tabItem { Label("Vakitler", systemImage: "clock.fill") }
                        .tag(Tab.vakitler)
                    QiblaView()
                        .tabItem { Label("Kıble", systemImage: "safari") }
                        .tag(Tab.kible)
                    ReligiousDaysView()
                        .tabItem { Label("Dini Günler", systemImage: "sparkles") }
                        .tag(Tab.gunler)
                    LockTabView()
                        .tabItem { Label("Kilit", systemImage: "lock") }
                        .tag(Tab.kilit)
                }
            } else {
                OnboardingView()
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { model.refresh() }
        }
    }
}
