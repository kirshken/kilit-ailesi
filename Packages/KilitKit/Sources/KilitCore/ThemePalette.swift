import Foundation

/// 0...1 arası sRGB renk. SwiftUI'dan bağımsızdır; eklentiler ve testler de kullanır.
public struct RGB: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = min(1, max(0, red))
        self.green = min(1, max(0, green))
        self.blue = min(1, max(0, blue))
    }

    /// WCAG göreli parlaklık.
    public var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// WCAG karşıtlık oranı (1...21).
    public func contrast(with other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    public func mixed(with other: RGB, _ amount: Double) -> RGB {
        RGB(red + (other.red - red) * amount,
            green + (other.green - green) * amount,
            blue + (other.blue - blue) * amount)
    }

    /// Aynı renk tonunda, verilen açıklıkta renk. Doygunluk `maxSaturation` ile sınırlanır.
    func toned(lightness: Double, maxSaturation: Double) -> RGB {
        let hi = max(red, green, blue), lo = min(red, green, blue), delta = hi - lo
        let l = (hi + lo) / 2
        let own = delta < 0.0001 ? 0 : delta / (1 - abs(2 * l - 1))
        let chroma = min(own, maxSaturation) * (1 - abs(2 * lightness - 1))
        let base = lightness - chroma / 2
        guard delta >= 0.0001 else { return RGB(lightness, lightness, lightness) }
        return RGB(base + (red - lo) / delta * chroma,
                   base + (green - lo) / delta * chroma,
                   base + (blue - lo) / delta * chroma)
    }

    /// Zeminde okunana kadar `target` rengine (siyah ya da beyaz) yaklaştırır.
    func readable(on background: RGB, ratio: Double, toward target: RGB) -> RGB {
        for step in 0...50 {
            let candidate = mixed(with: target, Double(step) / 50)
            if candidate.contrast(with: background) >= ratio { return candidate }
        }
        return target
    }
}

/// Kullanıcının renk seçimi: hazır beş paletten biri ya da kendi üç rengi.
public struct ThemePalette: Codable, Hashable, Sendable {
    /// Bir temanın (açık ya da koyu) ekranda kullanılan renkleri.
    public struct Shades: Hashable, Sendable {
        public let accent: RGB
        public let background: RGB
        public let card: RGB
        public let track: RGB
        public let sun: RGB
    }

    /// Düğmeler, simgeler ve seçili öğeler.
    public var accent: RGB
    /// Zemin tonu: açık temada açığı, koyu temada koyusu kullanılır.
    public var tint: RGB
    /// Güneş, kandil ve küçük vurgular.
    public var sun: RGB

    public init(accent: RGB, tint: RGB, sun: RGB) {
        self.accent = accent
        self.tint = tint
        self.sun = sun
    }

    public func shades(dark: Bool) -> Shades {
        let ink = dark ? RGB(1, 1, 1) : RGB(0, 0, 0)
        let card = tint.toned(lightness: dark ? 0.135 : 0.99, maxSaturation: dark ? 0.2 : 0.5)
        return Shades(
            // Düğmelerde yazı kart renginde olduğundan karşıtlık iki yönde de geçerlidir.
            accent: accent.readable(on: card, ratio: 4.5, toward: ink),
            background: tint.toned(lightness: dark ? 0.08 : 0.94, maxSaturation: dark ? 0.2 : 0.4),
            card: card,
            track: tint.toned(lightness: dark ? 0.235 : 0.85, maxSaturation: dark ? 0.12 : 0.25),
            sun: sun.readable(on: card, ratio: 2, toward: ink)
        )
    }
}

public struct ThemeChoice: Codable, Hashable, Sendable {
    public enum Preset: String, Codable, CaseIterable, Sendable {
        case yesil, mavi, gul, toprak, mor

        public var title: String {
            switch self {
            case .yesil: return L("Zümrüt")
            case .mavi: return L("Gece mavisi")
            case .gul: return L("Gül kurusu")
            case .toprak: return L("Toprak")
            case .mor: return L("Lavanta")
            }
        }

        public var palette: ThemePalette {
            switch self {
            case .yesil: return ThemePalette(accent: RGB(0.15, 0.47, 0.40), tint: RGB(0.80, 0.74, 0.62), sun: RGB(0.86, 0.62, 0.25))
            case .mavi: return ThemePalette(accent: RGB(0.16, 0.36, 0.66), tint: RGB(0.50, 0.62, 0.80), sun: RGB(0.90, 0.64, 0.24))
            case .gul: return ThemePalette(accent: RGB(0.68, 0.27, 0.38), tint: RGB(0.82, 0.62, 0.62), sun: RGB(0.85, 0.58, 0.30))
            case .toprak: return ThemePalette(accent: RGB(0.62, 0.33, 0.17), tint: RGB(0.80, 0.68, 0.52), sun: RGB(0.80, 0.60, 0.18))
            case .mor: return ThemePalette(accent: RGB(0.43, 0.32, 0.68), tint: RGB(0.68, 0.62, 0.82), sun: RGB(0.88, 0.60, 0.34))
            }
        }
    }

    /// `nil` ise kullanıcının kendi paleti geçerlidir.
    public var preset: Preset?
    /// Kullanıcının paleti. Hazır palete geçince silinmez.
    public var custom: ThemePalette

    public init(preset: Preset? = .yesil, custom: ThemePalette = Preset.yesil.palette) {
        self.preset = preset
        self.custom = custom
    }

    public var palette: ThemePalette { preset?.palette ?? custom }

    public static let storageKey = "kilit.theme"
}
