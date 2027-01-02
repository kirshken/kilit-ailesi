import SwiftUI
import KilitCore
import KilitDesign

/// Apple'ın Ekran Süresi penceresinden önce gösterilen sade anlatım.
/// Amaç: kullanıcı neye izin verdiğini, ne kilitleneceğini ve nasıl açılacağını bilsin.
struct LockExplainerView: View {
    let settings: LockSettings
    let primaryTitle: String
    let primaryAction: () -> Void
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil

    /// Kurulum dışında açılınca ilerleme çizgileri gizlenir.
    var showsProgress = true
    private var slot: TimeSlot { showsProgress ? .ikindi : .aksam }

    var body: some View {
        IntroPage(slot: slot, showsProgress: showsProgress, title: L("Kilit nasıl çalışır?"),
                  message: L("Dört kısa madde, sonra Apple izin isteyecek.")) {
            IntroPoint(title: L("Sadece seçtiğiniz uygulamalar"),
                       text: L("Sosyal medya, oyun ya da istediğiniz uygulamalar. Telefon ve Mesajlar açık kalır."))
            IntroPoint(title: L("Yalnızca namaz vaktinde"),
                       text: L("\(settings.rangeText) Ayarlar'dan değiştirebilirsiniz."))
            IntroPoint(title: L("\"Kıldım\" deyince açılır"),
                       text: L("Acil bir durumda kilit ekranındaki düğmeyle, kısa bir beklemeden sonra da açabilirsiniz."))
            IntroPoint(title: L("Her şey telefonunuzda"),
                       text: L("Hangi uygulamayı ne kadar kullandığınızı göremeyiz. Hiçbir bilgi dışarı gönderilmez."))
            Text(L("Apple'ın penceresinde \"Ekran Süresi\" iznini onaylamanız yeterli. Uygulamayı silince izin de kalkar."))
                .font(.sky(15, relativeTo: .footnote))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(22)
        } footer: {
            IntroButton(primaryTitle, slot, action: primaryAction)
            if let secondaryTitle, let secondaryAction { IntroLink(secondaryTitle, action: secondaryAction) }
        }
    }
}

/// Ayarlardan ya da ana ekrandan açılan kurulum: anlatım, Apple izni, uygulama seçimi.
struct LockSetupView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showPicker = false

    var body: some View {
        NavigationStack {
            Group {
                if !model.isAuthorized {
                    LockExplainerView(
                        settings: model.settings,
                        primaryTitle: L("Devam et"),
                        primaryAction: {
                            Task { await model.requestAuthorization() }
                        },
                        showsProgress: false
                    )
                } else {
                    IntroPage(slot: .aksam, showsProgress: false,
                              title: model.hasSelection ? L("Kilit hazır") : L("Hangi uygulamalar kilitlensin?"),
                              message: model.hasSelection
                                  ? L("Bir sonraki vakitte seçtiğiniz uygulamalar kilitlenecek.")
                                  : L("Genelde sosyal medya ve oyunlar seçilir. Telefon, Mesajlar ve Haritalar'ı seçmemenizi öneririz.")) {
                        EmptyView()
                    } footer: {
                        IntroButton(model.hasSelection ? L("Tamam") : L("Uygulamaları seç"), .aksam) {
                            if model.hasSelection { dismiss() } else { showPicker = true }
                        }
                    }
                    .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
                }
            }
            .toolbarBackground(Sky.sunset, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Kapat")) { dismiss() }
                }
            }
        }
    }
}
