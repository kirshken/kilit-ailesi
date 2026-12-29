import SwiftUI
import KilitDesign

/// Apple'ın Ekran Süresi penceresinden önce gösterilen sade anlatım.
/// Amaç: kullanıcı neye izin verdiğini, ne kilitleneceğini ve nasıl açılacağını bilsin.
struct LockExplainerView: View {
    let maxLockMinutes: Int
    let primaryTitle: String
    let primaryAction: () -> Void
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Spacing.m) {
            ScrollView {
                VStack(spacing: Spacing.l) {
                    LockIllustration()
                        .padding(.top, Spacing.m)
                    VStack(spacing: Spacing.s) {
                        Text("Kilit nasıl çalışır?")
                            .font(.title2.bold())
                        Text("Dört kısa madde, sonra Apple izin isteyecek.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)

                    VStack(alignment: .leading, spacing: Spacing.m) {
                        InfoRow(systemImage: "square.grid.2x2.fill",
                                title: "Sadece seçtiğiniz uygulamalar",
                                message: "Sosyal medya, oyun ya da istediğiniz uygulamalar. Telefon ve Mesajlar açık kalır.")
                        InfoRow(systemImage: "clock.fill",
                                title: "Yalnızca namaz vaktinde",
                                message: "Kilit vakitle başlar, en fazla \(maxLockMinutes) dakika sürer. Zamanını Ayarlar'dan değiştirebilirsiniz.")
                        InfoRow(systemImage: "checkmark.circle.fill",
                                title: "\"Kıldım\" deyince açılır",
                                message: "Acil bir durumda kilit ekranındaki düğmeyle, kısa bir beklemeden sonra da açabilirsiniz.")
                        InfoRow(systemImage: "lock.shield.fill",
                                title: "Her şey telefonunuzda",
                                message: "Hangi uygulamayı ne kadar kullandığınızı göremeyiz. Hiçbir bilgi dışarı gönderilmez.")
                    }
                }
                .padding(.horizontal, Spacing.l)
            }

            VStack(spacing: Spacing.xs) {
                Text("Apple'ın penceresinde \"Ekran Süresi\" iznini onaylamanız yeterli. Uygulamayı silince izin de kalkar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, Spacing.xs)
                PrimaryButton(primaryTitle, action: primaryAction)
                if let secondaryTitle, let secondaryAction {
                    SecondaryButton(secondaryTitle, action: secondaryAction)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, Spacing.m)
        }
    }
}

/// Küçük çizim: bir telefon, birkaç uygulama, bazıları kilitli; üstte vakit rozeti.
struct LockIllustration: View {
    @Environment(\.kilitTheme) private var theme

    private let tiles: [(Color, Bool)] = [
        (.pink, true), (.blue, false), (.orange, true),
        (.green, false), (.purple, true), (.teal, false),
        (.indigo, false), (.red, true), (.yellow, false),
    ]

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 28)
                .fill(Color(.secondarySystemBackground))
                .overlay(RoundedRectangle(cornerRadius: 28).stroke(Color(.separator), lineWidth: 1))
                .frame(width: 150, height: 200)

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 12), count: 3), spacing: 12) {
                ForEach(tiles.indices, id: \.self) { i in
                    let (color, locked) = tiles[i]
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(color.opacity(locked ? 0.25 : 0.85))
                            .frame(width: 30, height: 30)
                        if locked {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(theme.accent)
                        }
                    }
                }
            }
            .padding(.top, 58)

            HStack(spacing: 4) {
                Image(systemName: "moon.stars.fill")
                Text("Öğle vakti")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(theme.accent, in: Capsule())
            .offset(y: 16)
        }
        .frame(height: 200)
        .accessibilityHidden(true)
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
                        maxLockMinutes: model.settings.maxLockMinutes,
                        primaryTitle: "Devam et",
                        primaryAction: {
                            Task { await model.requestAuthorization() }
                        }
                    )
                } else {
                    OnboardingPage(
                        systemImage: model.hasSelection ? "checkmark.circle.fill" : "apps.iphone",
                        title: model.hasSelection ? "Kilit hazır" : "Hangi uygulamalar kilitlensin?",
                        message: model.hasSelection
                            ? "Bir sonraki vakitte seçtiğiniz uygulamalar kilitlenecek."
                            : "Genelde sosyal medya ve oyunlar seçilir. Telefon, Mesajlar ve Haritalar'ı seçmemenizi öneririz.",
                        buttonTitle: model.hasSelection ? "Tamam" : "Uygulamaları seç"
                    ) {
                        if model.hasSelection { dismiss() } else { showPicker = true }
                    }
                    .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
    }
}
