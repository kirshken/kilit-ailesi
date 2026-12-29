import KilitCore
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
                    title: L("Vakit girince telefon beklesin"),
                    message: AppConfig.lockFeatureEnabled
                        ? L("Namaz vakitlerini Diyanet'in yöntemiyle gösterir, isterseniz vakit girince seçtiğiniz uygulamaları kilitler.")
                        : L("Namaz vakitlerini Diyanet'in yöntemiyle gösterir; kıble, Kur'an, zikir ve kaza takibi de burada."),
                    buttonTitle: L("Başlayalım")
                ) { step = .city }
            case .city:
                cityStep
            case .lock:
                LockExplainerView(
                    settings: model.settings,
                    primaryTitle: L("Kilidi kur"),
                    primaryAction: {
                        Task {
                            let ok = await model.requestAuthorization()
                            step = ok ? .apps : .done
                        }
                    },
                    secondaryTitle: L("Şimdilik geç"),
                    secondaryAction: { step = .done }
                )
            case .apps:
                OnboardingPage(
                    systemImage: "apps.iphone",
                    title: L("Hangi uygulamalar kilitlensin?"),
                    message: L("Genelde sosyal medya ve oyunlar seçilir. Telefon, Mesajlar ve Haritalar'ı seçmemenizi öneririz."),
                    buttonTitle: model.hasSelection ? L("Devam") : L("Uygulamaları seç")
                ) {
                    if model.hasSelection { step = .done } else { showPicker = true }
                }
                .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
            case .done:
                OnboardingPage(
                    systemImage: "checkmark.circle.fill",
                    title: L("Hazır"),
                    message: !AppConfig.lockFeatureEnabled
                        ? L("Vakitler hazır. Bildirimleri Ayarlar'dan düzenleyebilirsiniz.")
                        : model.isLockReady
                        ? L("Bir sonraki vakitte kilit devreye girecek. Vakitleri ve süreyi Ayarlar'dan değiştirebilirsiniz.")
                        : L("Vakitler hazır. Kilidi istediğiniz zaman Ayarlar'dan kurabilirsiniz."),
                    buttonTitle: L("Bitir")
                ) { model.finishOnboarding() }
            }
        }
        .sheet(isPresented: $showLocations) { LocationPickerView() }
        .alert(L("Bir sorun var"), isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button(L("Tamam"), role: .cancel) {}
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
            Text(L("Hangi şehirdesiniz?"))
                .font(.title.bold())
            Text(L("Vakitler şehre göre değişir. Konumunuz yalnızca hesap için kullanılır ve telefonda kalır."))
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
                PrimaryButton(L("Devam")) { step = AppConfig.lockFeatureEnabled ? .lock : .done }
                SecondaryButton(L("Şehri değiştir")) { showLocations = true }
            } else {
                PrimaryButton(finder.isSearching ? L("Konum bulunuyor…") : L("Konumumu kullan")) {
                    finder.find { model.setLocation($0) }
                }
                SecondaryButton(L("Listeden seç")) { showLocations = true }
            }
        }
        .padding(Spacing.l)
    }
}
