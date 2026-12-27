import SwiftUI
import FamilyControls
import KilitDesign

/// 4 adımlı karşılama: tanıtım, Ekran Süresi izni, uygulama seçimi, hazır.
/// Kural: her ekranda tek ana düğme, ilk açılıştan sonra 60 saniyede kilit kurulu.
struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var step = 0
    @State private var showPicker = false

    var body: some View {
        Group {
            switch step {
            case 0:
                OnboardingPage(
                    systemImage: "moon.stars.fill",
                    title: "Vakit girince telefon beklesin",
                    message: "Namaz vakti girdiğinde seçtiğiniz uygulamalar kilitlenir. \"Kıldım\" deyince açılır.",
                    buttonTitle: "Başlayalım"
                ) { step = 1 }
            case 1:
                OnboardingPage(
                    systemImage: "hourglass",
                    title: "Ekran Süresi izni",
                    message: "Kilit için Apple'ın Ekran Süresi iznine ihtiyaç var. Hangi uygulamaları kullandığınızı göremeyiz; her şey telefonunuzda kalır.",
                    buttonTitle: "İzin ver"
                ) {
                    Task {
                        await model.requestAuthorization()
                        step = 2
                    }
                }
            case 2:
                OnboardingPage(
                    systemImage: "apps.iphone",
                    title: "Hangi uygulamalar kilitlensin?",
                    message: "Genelde sosyal medya ve oyunlar seçilir. Acil durumlar için Telefon, Mesajlar ve Haritalar'ı seçmemenizi öneririz.",
                    buttonTitle: model.hasSelection ? "Devam" : "Uygulamaları seç"
                ) {
                    if model.hasSelection { step = 3 } else { showPicker = true }
                }
                .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
            default:
                OnboardingPage(
                    systemImage: "checkmark.circle.fill",
                    title: "Hazır",
                    message: "Bir sonraki vakitte kilit devreye girecek. Ayarlardan vakitleri ve süreyi değiştirebilirsiniz.",
                    buttonTitle: "Bitir"
                ) { model.finishOnboarding() }
            }
        }
        .alert("Bir sorun var", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
