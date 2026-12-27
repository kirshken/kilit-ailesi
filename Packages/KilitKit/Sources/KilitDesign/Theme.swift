// Ortak tasarım sistemi. Her uygulama yalnızca vurgu rengini ve ikonunu değiştirir.
#if canImport(SwiftUI)
import SwiftUI

public struct KilitTheme: Sendable {
    public var accent: Color
    public var accentSoft: Color

    public init(accent: Color, accentSoft: Color) {
        self.accent = accent
        self.accentSoft = accentSoft
    }

    /// Namaz kilidi: sakin yeşil.
    public static let namaz = KilitTheme(accent: Color(red: 0.13, green: 0.52, blue: 0.40),
                                         accentSoft: Color(red: 0.13, green: 0.52, blue: 0.40).opacity(0.12))
    /// Odak (bağımlılık) uygulaması: sakin mavi.
    public static let odak = KilitTheme(accent: Color(red: 0.20, green: 0.42, blue: 0.78),
                                        accentSoft: Color(red: 0.20, green: 0.42, blue: 0.78).opacity(0.12))
}

/// Boşluk ve köşe ölçüleri: tüm ekranlarda aynı ritim.
public enum Spacing {
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 16
    public static let l: CGFloat = 24
    public static let xl: CGFloat = 32
    public static let radius: CGFloat = 16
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
#endif
