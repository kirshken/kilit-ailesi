import KilitCore
import KilitDesign
import SwiftUI

/// Giriş ekranlarının ortak düzeni: üstte vaktin renginde başlık, ortada içerik, altta düğmeler.
/// Her adım günün bir sonraki vaktinin rengini alır; üstteki altı çizgi ilerlemeyi gösterir.
struct IntroPage<Content: View, Footer: View>: View {
    let slot: TimeSlot
    /// Kurulum dışında (kilidi sonradan kurma) ilerleme çizgileri gösterilmez.
    var showsProgress = true
    let title: String
    let message: String
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    content
                }
            }
            .overlay(alignment: .top) { slot.color.ignoresSafeArea(edges: .top).frame(height: 0) }
            VStack(spacing: 10) { footer }
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .background(Sky.paper)
        }
        .background(Sky.paper.ignoresSafeArea())
        .statusBarText(slot.onColor == .white ? .light : .dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsProgress {
                HStack(spacing: 4) {
                    ForEach(TimeSlot.allCases, id: \.self) { step in
                        Rectangle()
                            .fill(slot.onColor.opacity(reached(step) ? 1 : 0.3))
                            .frame(height: 5)
                    }
                }
                .padding(.bottom, 22)
                .accessibilityHidden(true)
            }
            Text(title)
                .font(.sky(40, .heavy, relativeTo: .largeTitle))
                .tracking(-1.5)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.sky(18, .semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(slot.onColor)
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(slot.color)
    }

    private func reached(_ step: TimeSlot) -> Bool {
        let all = TimeSlot.allCases
        return all.firstIndex(of: step)! <= all.firstIndex(of: slot)!
    }
}

/// Girişteki açıklama satırı.
struct IntroPoint: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.sky(20, .bold, relativeTo: .title3))
            Text(text).font(.sky(16, relativeTo: .callout)).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

/// Girişin ana düğmesi: vaktin renginde, köşeli.
struct IntroButton: View {
    let title: String
    let slot: TimeSlot
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, _ slot: TimeSlot, action: @escaping () -> Void) {
        self.title = title
        self.slot = slot
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.sky(19, .bold, relativeTo: .headline))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(isEnabled ? slot.onColor : Color.secondary)
                .background(isEnabled ? slot.color : Sky.line.opacity(0.6))
                // Koyu temada gece renkli düğme zeminde kaybolmasın.
                .overlay(Rectangle().stroke(Sky.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// İkincil seçenek: altı çizili yazı.
struct IntroLink: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).font(.sky(17, .bold)).underline()
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Uygulamanın yasal sayfaları.
enum LegalLinks {
    /// App Store'daki uygulamalar için geçerli olan Apple'ın standart kullanım koşulları.
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static var privacy: URL {
        let code = AppLanguage.code
        let page = ["tr", "en", "ar", "es", "de", "id", "ur", "fr", "zh"].first { code.hasPrefix($0) } ?? "en"
        return URL(string: "https://kirshken.github.io/kilit-ailesi/gizlilik/\(page).html")!
    }
}

/// Üç kare düğmeyle görünüm seçimi (giriş ve ayarlar).
struct AppearancePicker: View {
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Appearance.allCases) { item in
                let on = appearance == item.rawValue
                Button { appearance = item.rawValue } label: {
                    Text(item.title)
                        .font(.sky(16, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(on ? Sky.paper : Color.primary)
                        .background(on ? Color.primary : Sky.line.opacity(0.6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
