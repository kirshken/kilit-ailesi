// Ortak tasarım sistemi. Her uygulama yalnızca vurgu rengini ve ikonunu değiştirir.
// Açık temada sıcak kum tonları, koyu temada kömür grisi; vurgu rengi uygulamaya özel.
#if canImport(SwiftUI)
import SwiftUI
import KilitCore
#if canImport(UIKit)
import UIKit
#endif

public struct KilitTheme: Sendable {
    public var accent: Color
    public var accentSoft: Color
    /// Ekran zemini.
    public var background: Color
    /// Kart zemini.
    public var card: Color
    /// Güneş ve küçük vurgular için altın sarısı.
    public var sun: Color
    /// Yay ve ilerleme çubuklarının boş kısmı.
    public var track: Color

    public init(accent: Color, accentSoft: Color, background: Color = KilitTheme.sandBackground,
                card: Color = KilitTheme.sandCard, sun: Color = KilitTheme.gold, track: Color = KilitTheme.sandTrack) {
        self.accent = accent
        self.accentSoft = accentSoft
        self.background = background
        self.card = card
        self.sun = sun
        self.track = track
    }

    /// Namaz kilidi: sakin yeşil.
    public static let namaz = KilitTheme(
        accent: dynamic(light: (0.15, 0.47, 0.40), dark: (0.42, 0.78, 0.68)),
        accentSoft: dynamic(light: (0.15, 0.47, 0.40), dark: (0.42, 0.78, 0.68), alpha: 0.14)
    )
    /// Kullanıcının seçtiği palet. Zümrüt, uygulamanın özgün renkleridir.
    public init(_ choice: ThemeChoice) {
        guard choice.preset != .yesil else { self = .namaz; return }
        let light = choice.palette.shades(dark: false), dark = choice.palette.shades(dark: true)
        func color(_ key: KeyPath<ThemePalette.Shades, RGB>, alpha: Double = 1) -> Color {
            let l = light[keyPath: key], d = dark[keyPath: key]
            return Self.dynamic(light: (l.red, l.green, l.blue), dark: (d.red, d.green, d.blue), alpha: alpha)
        }
        self.init(accent: color(\.accent), accentSoft: color(\.accent, alpha: 0.14), background: color(\.background),
                  card: color(\.card), sun: color(\.sun), track: color(\.track))
    }

    /// Odak (bağımlılık) uygulaması: sakin mavi.
    public static let odak = KilitTheme(
        accent: dynamic(light: (0.20, 0.42, 0.78), dark: (0.48, 0.66, 0.96)),
        accentSoft: dynamic(light: (0.20, 0.42, 0.78), dark: (0.48, 0.66, 0.96), alpha: 0.14)
    )

    public static let sandBackground = dynamic(light: (0.955, 0.945, 0.925), dark: (0.075, 0.085, 0.09))
    public static let sandCard = dynamic(light: (1.0, 0.995, 0.985), dark: (0.125, 0.14, 0.145))
    public static let sandTrack = dynamic(light: (0.88, 0.86, 0.82), dark: (0.22, 0.24, 0.25))
    public static let gold = dynamic(light: (0.86, 0.62, 0.25), dark: (0.96, 0.80, 0.45))

    /// Açık ve koyu temaya göre değişen renk.
    public static func dynamic(light: (Double, Double, Double), dark: (Double, Double, Double), alpha: Double = 1) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: alpha)
        })
        #else
        return Color(red: light.0, green: light.1, blue: light.2, opacity: alpha)
        #endif
    }
}

/// Boşluk ve köşe ölçüleri: tüm ekranlarda aynı ritim.
public enum Spacing {
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 16
    public static let l: CGFloat = 24
    public static let xl: CGFloat = 32
    public static let radius: CGFloat = 22

    /// Başlıkla altındaki açıklamanın arası. Urduca harfler satırdan taştığı için orada daha geniş.
    public static func lines(_ base: CGFloat) -> CGFloat { AppLanguage.code == "ur" ? base + 7 : base }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = KilitTheme.namaz
}

public extension EnvironmentValues {
    var kilitTheme: KilitTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Bölüm başlığı.
public struct SectionLabel: View {
    private let text: String
    private let trailing: String?

    public init(_ text: String, trailing: String? = nil) {
        self.text = text
        self.trailing = trailing
    }

    public var body: some View {
        HStack {
            Text(text)
                .font(.custom("Schibsted Grotesk", size: 20, relativeTo: .title3).weight(.heavy))
            Spacer()
            if let trailing {
                Text(trailing).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
#endif
