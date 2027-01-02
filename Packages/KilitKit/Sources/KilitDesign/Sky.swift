// Günün gökyüzü renkleri ve uygulamanın yazı tipi; uygulama ile widget'lar ortak kullanır.
#if canImport(SwiftUI)
import SwiftUI
import KilitCore

/// Her vaktin kendi rengi vardır, açık ve koyu temada aynıdır.
public enum Sky {
    public static let ink = Color(red: 0.078, green: 0.082, blue: 0.169)
    public static let night = Color(red: 0.114, green: 0.137, blue: 0.314)
    public static let dawn = Color(red: 0.69, green: 0.267, blue: 0.416)
    public static let day = Color(red: 0.165, green: 0.435, blue: 0.678)
    public static let amber = Color(red: 0.949, green: 0.663, blue: 0.231)
    public static let sunset = Color(red: 0.765, green: 0.235, blue: 0.145)
    public static let late = Color(red: 0.169, green: 0.106, blue: 0.271)

    /// Düz zemin: kart yoktur, içerik doğrudan bunun üstündedir.
    public static let paper = KilitTheme.dynamic(light: (1, 1, 1), dark: (0.063, 0.067, 0.114))
    /// Gece renginin zemin üstünde küçük işaret olarak kullanılan hâli; koyu temada açılır.
    public static let nightMark = KilitTheme.dynamic(light: (0.114, 0.137, 0.314), dark: (0.55, 0.59, 0.9))
    public static let line = KilitTheme.dynamic(light: (0.863, 0.863, 0.902), dark: (0.2, 0.21, 0.29))
}

public extension NotifySlot {
    var color: Color {
        switch self {
        case .imsak: return Sky.night
        case .gunes: return Sky.dawn
        case .ogle: return Sky.day
        case .ikindi: return Sky.amber
        case .aksam: return Sky.sunset
        case .yatsi: return Sky.late
        }
    }

    /// Şeridin üstündeki yazı rengi.
    var onColor: Color { self == .ikindi ? Sky.ink : .white }
}

public extension RamadanCountdown {
    /// İftar beklenirken akşamın, sahurda imsağın rengi.
    var color: Color {
        switch self {
        case .before: return Sky.late
        case .iftar: return Sky.sunset
        case .sahur: return Sky.night
        case .eid: return Sky.amber
        }
    }

    var onColor: Color { self == .eid ? Sky.ink : .white }
}

public extension Font {
    /// Uygulamanın yazı tipi. İçinde olmayan harfler (Arapça, Çince) sistem yazı tipiyle gösterilir.
    static func sky(_ size: CGFloat, _ weight: Font.Weight = .medium, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Schibsted Grotesk", size: size, relativeTo: style).weight(weight)
    }

    /// Yazı boyu ayarıyla değişmeyen hâli: widget gibi ölçüsü sabit yerler için.
    static func skyFixed(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .custom("Schibsted Grotesk", fixedSize: size).weight(weight)
    }

    static func mushaf(_ size: CGFloat) -> Font { .custom("Amiri Quran", size: size) }
    static func mushafFixed(_ size: CGFloat) -> Font { .custom("Amiri Quran", fixedSize: size) }
}
#endif
