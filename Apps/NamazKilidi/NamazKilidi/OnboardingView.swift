import FamilyControls
import KilitCore
import KilitDesign
import SwiftUI

/// İlk ekran: uygulama ne yapar, görünüm, hangi izinler neden istenecek, koşullar.
struct WelcomeView: View {
    let start: () -> Void

    var body: some View {
        IntroPage(slot: .imsak, title: L("Vakit Geldi'ye hoş geldiniz"),
                  message: L("Namaz vakitleri, kıble, Kur'an ve günlük hedefler bir arada.")) {
            IntroPoint(title: L("Vakitler telefonda hesaplanır"),
                       text: L("Bulunduğunuz ülkede yaygın olan yöntemle. İnternet gerekmez."))
            if AppConfig.lockFeatureEnabled {
                IntroPoint(title: L("Vakit girince telefon beklesin"),
                           text: L("İsterseniz seçtiğiniz uygulamalar namaz vaktinde kilitlenir. Kılınca açılır."))
            }
            IntroPoint(title: L("Hesap yok, reklam yok"),
                       text: L("Bilgileriniz telefonunuzda kalır."))
            VStack(alignment: .leading, spacing: 10) {
                Text(L("Görünüm")).font(.sky(20, .bold, relativeTo: .title3)).accessibilityAddTraits(.isHeader)
                AppearancePicker()
            }
            .padding(22)
            .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
            IntroPoint(title: L("Sırada ne var?"),
                       text: L("Şehriniz için konum iznini, vakitleri haber vermek için bildirim iznini soracağız. İkisini de atlayabilirsiniz."))
        } footer: {
            IntroButton(L("Başlayalım"), .imsak, action: start)
            VStack(spacing: 2) {
                Text(L("Devam ederek kullanım koşullarını kabul edersiniz.")).foregroundStyle(.secondary)
                HStack(spacing: 18) {
                    Link(L("Kullanım koşulları"), destination: LegalLinks.terms)
                    Link(L("Gizlilik politikası"), destination: LegalLinks.privacy)
                }
                .tint(.primary)
                .underline()
                .frame(minHeight: 36)
            }
            .font(.sky(14, relativeTo: .footnote))
            .multilineTextAlignment(.center)
        }
    }
}

/// Karşılamadan sonraki adımlar: şehir, bildirim, kilit (atlanabilir), uygulamalar, ilk hedefler.
/// Kural: izin penceresi açılmadan önce nedeni yazılır, her adımda tek ana düğme vardır.
struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var step = Step.city
    @State private var showPicker = false
    @State private var showLocations = false
    @State private var goals: Set<Goal.Kind> = []
    @StateObject private var finder = LocationFinder()

    enum Step { case city, notifications, lock, apps, goals }

    var body: some View {
        Group {
            switch step {
            case .city: cityStep
            case .notifications: notificationStep
            case .lock:
                LockExplainerView(
                    settings: model.settings,
                    primaryTitle: L("Kilidi kur"),
                    primaryAction: {
                        Task {
                            let ok = await model.requestAuthorization()
                            step = ok ? .apps : .goals
                        }
                    },
                    secondaryTitle: L("Şimdilik geç"),
                    secondaryAction: { step = .goals }
                )
            case .apps:
                IntroPage(slot: .aksam, title: L("Hangi uygulamalar kilitlensin?"),
                          message: L("Genelde sosyal medya ve oyunlar seçilir. Telefon, Mesajlar ve Haritalar'ı seçmemenizi öneririz.")) {
                    EmptyView()
                } footer: {
                    IntroButton(model.hasSelection ? L("Devam") : L("Uygulamaları seç"), .aksam) {
                        if model.hasSelection { step = .goals } else { showPicker = true }
                    }
                    if !model.hasSelection { IntroLink(L("Şimdilik geç")) { step = .goals } }
                }
                .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
            case .goals: goalStep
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
        IntroPage(slot: .gunes, title: L("Hangi şehirdesiniz?"),
                  message: L("Vakitler şehre göre değişir. Konumunuz yalnızca hesap için kullanılır ve telefonda kalır.")) {
            if model.hasChosenLocation {
                IntroPoint(title: model.location.name,
                           text: model.calculation.effectiveMethod(for: model.location).title)
            } else {
                IntroPoint(title: L("Konum izni isteğe bağlı"),
                           text: L("Vermezseniz şehrinizi listeden seçersiniz. Kıble de konumunuzla daha doğru olur."))
            }
            if let message = finder.message { Text(message).font(.sky(16)).padding(22) }
        } footer: {
            if model.hasChosenLocation {
                IntroButton(L("Devam"), .gunes) { step = .notifications }
                IntroLink(L("Şehri değiştir")) { showLocations = true }
            } else {
                IntroButton(finder.isSearching ? L("Konum bulunuyor…") : L("Konumumu kullan"), .gunes) {
                    finder.find { model.setLocation($0) }
                }
                IntroLink(L("Listeden seç")) { showLocations = true }
            }
        }
    }

    private var notificationStep: some View {
        IntroPage(slot: .ogle, title: L("Vakit girince haber verelim mi?"),
                  message: L("Telefonunuz bildirim izni soracak. Reklam ya da duyuru göndermeyiz.")) {
            IntroPoint(title: L("Vakit bildirimleri"),
                       text: L("Her vakit için ayrı ayrı açıp kapatabilir, 5 ile 45 dakika önceye alabilirsiniz."))
            IntroPoint(title: L("İstediğiniz zaman değişir"),
                       text: L("Ayarlar'da Vakit bildirimleri bölümünde."))
        } footer: {
            IntroButton(L("Haber ver"), .ogle) {
                Task {
                    await NotificationScheduler.requestAuthorizationIfNeeded()
                    afterNotifications()
                }
            }
            IntroLink(L("Bildirim istemiyorum")) {
                for slot in KilitCoreSlots.all { model.notificationSettings[slot].minutesBefore = nil }
                // Kadir Gecesi hatırlatması açık kalırsa izin penceresi yine çıkar.
                model.ramadanNotifications.kadirReminder = false
                afterNotifications()
            }
        }
    }

    private func afterNotifications() { step = AppConfig.lockFeatureEnabled ? .lock : .goals }

    private var goalStep: some View {
        IntroPage(slot: .yatsi, title: L("Kendinize bir hedef seçin"),
                  message: L("Bir iki küçük hedef yeter. Hedef sekmesinden istediğiniz zaman değiştirirsiniz.")) {
            ForEach(Goal.Kind.allCases.filter { $0 != .custom }, id: \.self) { kind in
                let on = goals.contains(kind)
                Button {
                    if on { goals.remove(kind) } else { goals.insert(kind) }
                } label: {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: Spacing.lines(4)) {
                            Text(kind.title).font(.sky(20, .bold, relativeTo: .title3))
                            Text(kind.summary).font(.sky(16, relativeTo: .callout)).foregroundStyle(.secondary)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: on ? "checkmark.square.fill" : "square").font(.system(size: 28))
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .background(on ? Sky.amber.opacity(0.22) : .clear)
                    .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        } footer: {
            IntroButton(goals.isEmpty ? L("Hedefsiz başla") : L("Hedeflerle başla"), .yatsi) {
                for kind in Goal.Kind.allCases where goals.contains(kind) { model.goals.add(.starting(kind)) }
                model.finishOnboarding()
            }
        }
    }
}
