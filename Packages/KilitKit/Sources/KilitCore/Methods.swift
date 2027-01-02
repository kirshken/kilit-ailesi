import Foundation

/// İkindi vakti görüşü.
public enum AsrMethod: String, CaseIterable, Codable, Sendable {
    /// Gölge boyu bir kat (Şafii, Mâlikî, Hanbelî; Diyanet'in asr-ı evveli).
    case standard
    /// Gölge boyu iki kat (Hanefi; asr-ı sâni).
    case hanafi
}

/// Güneşin imsak/yatsı açısına inmediği yüksek enlemler için kural.
public enum HighLatitudeRule: String, CaseIterable, Codable, Sendable {
    case none, middleOfNight, seventhOfNight, angleBased

    func portion(angle: Double) -> Double {
        switch self {
        case .middleOfNight: return 1.0 / 2
        case .seventhOfNight: return 1.0 / 7
        case .angleBased, .none: return angle / 60
        }
    }
}

/// Kullanıcının vakit başına dakika ayarı (+/-).
public struct PrayerAdjustments: Codable, Hashable, Sendable {
    public var imsak = 0, gunes = 0, ogle = 0, ikindi = 0, aksam = 0, yatsi = 0
    public init(imsak: Int = 0, gunes: Int = 0, ogle: Int = 0, ikindi: Int = 0, aksam: Int = 0, yatsi: Int = 0) {
        self.imsak = imsak; self.gunes = gunes; self.ogle = ogle
        self.ikindi = ikindi; self.aksam = aksam; self.yatsi = yatsi
    }
    public var isZero: Bool { self == PrayerAdjustments() }
}

public struct MethodOffsets: Hashable, Sendable {
    public var imsak = 0.0, gunes = 0.0, ogle = 0.0, ikindi = 0.0, aksam = 0.0, yatsi = 0.0
}

public struct MethodParameters: Hashable, Sendable {
    public let fajrAngle: Double
    public let ishaAngle: Double?
    public let ishaMinutes: Double?
    public let ramadanIshaExtra: Double
    public let offsets: MethodOffsets
}

/// Dünyada yaygın hesap yöntemleri. Varsayılan, bulunulan ülkenin yaygın yöntemidir;
/// her yöntem her ülkede seçilebilir.
public enum CalculationMethod: String, CaseIterable, Codable, Sendable {
    case diyanet, mwl, isna, egypt, karachi, ummAlQura, dubai, kuwait, qatar, muis, jakim, kemenag, uoif, russia

    /// Kısa ad (yerelleştirme anahtarı olarak da kullanılır).
    public var title: String {
        switch self {
        case .diyanet: return L("Diyanet İşleri Başkanlığı (Türkiye)")
        case .mwl: return L("Muslim World League")
        case .isna: return L("ISNA (Kuzey Amerika)")
        case .egypt: return L("Mısır Genel Araştırma Kurumu")
        case .karachi: return L("Karaçi İslami İlimler Üniversitesi")
        case .ummAlQura: return L("Ümmülkurâ (Mekke)")
        case .dubai: return L("Dubai (BAE)")
        case .kuwait: return L("Kuveyt")
        case .qatar: return L("Katar")
        case .muis: return L("MUIS (Singapur)")
        case .jakim: return L("JAKIM (Malezya)")
        case .kemenag: return L("Kemenag (Endonezya)")
        case .uoif: return L("UOIF (Fransa)")
        case .russia: return L("Rusya Müslümanları Dini İdaresi")
        }
    }

    public var parameters: MethodParameters {
        let none = MethodOffsets()
        switch self {
        case .diyanet:
            // Diyanet'in yayınladığı vakitlerle ayarlanmış temkinler (bkz. DiyanetCalculatorTests).
            return MethodParameters(fajrAngle: 18, ishaAngle: 17, ishaMinutes: nil, ramadanIshaExtra: 0,
                                    offsets: MethodOffsets(imsak: 0, gunes: -7, ogle: 4.5, ikindi: 3.5, aksam: 6.5, yatsi: -0.5))
        case .mwl: return MethodParameters(fajrAngle: 18, ishaAngle: 17, ishaMinutes: nil, ramadanIshaExtra: 0, offsets: none)
        case .isna: return MethodParameters(fajrAngle: 15, ishaAngle: 15, ishaMinutes: nil, ramadanIshaExtra: 0, offsets: none)
        case .egypt: return MethodParameters(fajrAngle: 19.5, ishaAngle: 17.5, ishaMinutes: nil, ramadanIshaExtra: 0, offsets: none)
        case .karachi: return MethodParameters(fajrAngle: 18, ishaAngle: 18, ishaMinutes: nil, ramadanIshaExtra: 0, offsets: none)
        case .ummAlQura: return MethodParameters(fajrAngle: 18.5, ishaAngle: nil, ishaMinutes: 90, ramadanIshaExtra: 30, offsets: none)
        case .dubai:
            return MethodParameters(fajrAngle: 18.2, ishaAngle: 18.2, ishaMinutes: nil, ramadanIshaExtra: 0,
                                    offsets: MethodOffsets(imsak: 0, gunes: -3, ogle: 3, ikindi: 3, aksam: 3, yatsi: 0))
        case .kuwait: return MethodParameters(fajrAngle: 18, ishaAngle: 17.5, ishaMinutes: nil, ramadanIshaExtra: 0, offsets: none)
        case .qatar: return MethodParameters(fajrAngle: 18, ishaAngle: nil, ishaMinutes: 90, ramadanIshaExtra: 0, offsets: none)
        case .muis: return MethodParameters(fajrAngle: 20, ishaAngle: 18, ishaMinutes: nil, ramadanIshaExtra: 0, offsets: none)
        case .jakim: return MethodParameters(fajrAngle: 20, ishaAngle: 18, ishaMinutes: nil, ramadanIshaExtra: 0, offsets: none)
        case .kemenag:
            // Kemenag 20°/18° ve her vakte 2 dakikalık ihtiyat (güneşe -2).
            return MethodParameters(fajrAngle: 20, ishaAngle: 18, ishaMinutes: nil, ramadanIshaExtra: 0,
                                    offsets: MethodOffsets(imsak: 2, gunes: -2, ogle: 2, ikindi: 2, aksam: 2, yatsi: 2))
        case .uoif: return MethodParameters(fajrAngle: 12, ishaAngle: 12, ishaMinutes: nil, ramadanIshaExtra: 0, offsets: none)
        case .russia: return MethodParameters(fajrAngle: 16, ishaAngle: 15, ishaMinutes: nil, ramadanIshaExtra: 0, offsets: none)
        }
    }

    /// Ülkenin yaygın yöntemi (ISO 3166 kodu). Bilinmiyorsa Muslim World League.
    public static func defaultFor(countryCode: String?) -> CalculationMethod {
        switch countryCode?.uppercased() {
        case "TR", "CY", "AZ": return .diyanet
        case "SA", "YE": return .ummAlQura
        case "AE": return .dubai
        case "KW": return .kuwait
        case "QA", "BH", "OM": return .qatar
        case "EG", "SD", "LY", "SY", "LB", "IQ", "JO", "PS": return .egypt
        case "PK", "IN", "BD", "AF", "LK", "NP": return .karachi
        case "US", "CA": return .isna
        case "FR": return .uoif
        case "SG": return .muis
        case "MY", "BN": return .jakim
        case "ID": return .kemenag
        case "RU", "KZ", "UZ", "KG", "TJ", "TM": return .russia
        default: return .mwl
        }
    }
}

extension AsrMethod {
    /// Güney Asya'da yaygın olan Hanefi ikindi; diğer yerlerde standart.
    public static func defaultFor(countryCode: String?) -> AsrMethod {
        switch countryCode?.uppercased() {
        case "PK", "IN", "BD", "AF": return .hanafi
        default: return .standard
        }
    }
}

extension HighLatitudeRule {
    /// 48. paralelin kuzeyinde (ve güneyinde) açıya dayalı kural, diğer yerlerde gerek yok.
    public static func defaultFor(latitude: Double) -> HighLatitudeRule {
        abs(latitude) >= 48 ? .angleBased : .none
    }
}

/// Kullanıcının hesap tercihleri.
public struct CalculationSettings: Codable, Hashable, Sendable {
    /// Açıkken yöntem ve ikindi görüşü bulunulan ülkeye göre seçilir.
    public var automatic: Bool
    public var method: CalculationMethod
    public var asr: AsrMethod
    /// `nil`: enleme göre otomatik.
    public var highLatitude: HighLatitudeRule?
    public var adjustments: PrayerAdjustments

    public init(automatic: Bool = true, method: CalculationMethod = .diyanet, asr: AsrMethod = .standard,
                highLatitude: HighLatitudeRule? = nil, adjustments: PrayerAdjustments = PrayerAdjustments()) {
        self.automatic = automatic
        self.method = method
        self.asr = asr
        self.highLatitude = highLatitude
        self.adjustments = adjustments
    }

    /// Yere göre geçerli yöntem.
    public func effectiveMethod(for location: PrayerLocation) -> CalculationMethod {
        automatic ? CalculationMethod.defaultFor(countryCode: location.resolvedCountryCode) : method
    }

    public func effectiveAsr(for location: PrayerLocation) -> AsrMethod {
        automatic ? AsrMethod.defaultFor(countryCode: location.resolvedCountryCode) : asr
    }

    public func effectiveHighLatitude(for location: PrayerLocation) -> HighLatitudeRule {
        highLatitude ?? HighLatitudeRule.defaultFor(latitude: location.latitude)
    }

    public func calculator(for location: PrayerLocation) -> PrayerCalculator {
        PrayerCalculator(method: effectiveMethod(for: location), asr: effectiveAsr(for: location),
                         highLatitude: effectiveHighLatitude(for: location), adjustments: adjustments)
    }

    public static let storageKey = "kilit.calculation"
}

extension PrayerLocation {
    /// Ülke kodu; eski kayıtlarda yoksa il ya da Türkiye sınırları içindeki konum için "TR".
    public var resolvedCountryCode: String? {
        if let countryCode { return countryCode }
        if plate != nil { return "TR" }
        if (35.8...42.2).contains(latitude) && (25.6...44.9).contains(longitude) { return "TR" }
        return nil
    }
}
