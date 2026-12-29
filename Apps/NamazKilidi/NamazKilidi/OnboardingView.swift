import SwiftUI
import FamilyControls
import KilitDesign

/// Karşılama: tanıtım, şehir, kilit anlatımı (atlanabilir), uygulama seçimi, hazır.
/// Kural: her ekranda tek ana düğme. Kilit kurulumu atlanırsa Ayarlar'dan sonra yapılır.
struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @State private var step = Step.welcome
    @State private var showPicker = false
    @State private var showLocations = false
    @StateObject private var finder = LocationFinder()

    enum Step { case welcome, city, lock, apps, done }

    var body: some View {
        Group {
            switch step {
            case .welcome:
                OnboardingPage(
                    systemImage: "moon.stars.fill",
                    title: "Vakit girince telefon beklesin",
                    message: AppConfig.lockFeatureEnabled
                        ? "Namaz vakitlerini Diyanet'in yöntemiyle gösterir, isterseniz vakit girince seçtiğiniz uygulamaları kilitler."
                        : "Namaz vakitlerini Diyanet'in yöntemiyle gösterir; kıble, Kur'an, zikir ve kaza takibi de burada.",
                    buttonTitle: "Başlayalım"
                ) { step = .city }
            case .city:
                cityStep
            case .lock:
                LockExplainerView(
                    maxLockMinutes: model.settings.maxLockMinutes,
                    primaryTitle: "Kilidi kur",
                    primaryAction: {
                        Task {
                            let ok = await model.requestAuthorization()
                            step = ok ? .apps : .done
                        }
                    },
                    secondaryTitle: "Şimdilik geç",
                    secondaryAction: { step = .done }
                )
            case .apps:
                OnboardingPage(
                    systemImage: "apps.iphone",
                    title: "Hangi uygulamalar kilitlensin?",
                    message: "Genelde sosyal medya ve oyunlar seçilir. Telefon, Mesajlar ve Haritalar'ı seçmemenizi öneririz.",
                    buttonTitle: model.hasSelection ? "Devam" : "Uygulamaları seç"
                ) {
                    if model.hasSelection { step = .done } else { showPicker = true }
                }
                .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
            case .done:
                OnboardingPage(
                    systemImage: "checkmark.circle.fill",
                    title: "Hazır",
                    message: !AppConfig.lockFeatureEnabled
                        ? "Vakitler hazır. Bildirimleri Ayarlar'dan düzenleyebilirsiniz."
                        : model.isLockReady
                        ? "Bir sonraki vakitte kilit devreye girecek. Vakitleri ve süreyi Ayarlar'dan değiştirebilirsiniz."
                        : "Vakitler hazır. Kilidi istediğiniz zaman Ayarlar'dan kurabilirsiniz.",
                    buttonTitle: "Bitir"
                ) { model.finishOnboarding() }
            }
        }
        .sheet(isPresented: $showLocations) { LocationPickerView() }
        .alert("Bir sorun var", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var cityStep: some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 56))
                .foregroundStyle(theme.accent)
            Text("Hangi şehirdesiniz?")
                .font(.title.bold())
            Text("Vakitler şehre göre değişir. Konumunuz yalnızca hesap için kullanılır ve telefonda kalır.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if model.hasChosenLocation {
                Label(model.location.name, systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(theme.accent)
            }
            if let message = finder.message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            if model.hasChosenLocation {
                PrimaryButton("Devam") { step = AppConfig.lockFeatureEnabled ? .lock : .done }
                SecondaryButton("Şehri değiştir") { showLocations = true }
            } else {
                PrimaryButton(finder.isSearching ? "Konum bulunuyor…" : "Konumumu kullan") {
                    finder.find { model.setLocation($0) }
                }
                SecondaryButton("Listeden seç") { showLocations = true }
            }
        }
        .padding(Spacing.l)
    }
}
