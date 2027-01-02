import Foundation

/// Vakitlerin hesaplandığı yer. Sadece cihazda saklanır.
public struct PrayerLocation: Codable, Hashable, Sendable, Identifiable {
    public var name: String
    public var latitude: Double
    public var longitude: Double
    /// İl plaka kodu; kullanıcının kendi konumu için `nil`.
    public var plate: Int?
    /// Ülke kodu (ISO 3166, ör. "TR"). Hesap yöntemini otomatik seçmek için.
    public var countryCode: String?

    public var id: String { plate.map { "il-\($0)" } ?? "konum-\(latitude),\(longitude)" }

    public init(name: String, latitude: Double, longitude: Double, plate: Int? = nil, countryCode: String? = nil) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.plate = plate
        self.countryCode = countryCode ?? (plate != nil ? "TR" : nil)
    }

    /// Seçim yapılmadıysa kullanılan yer.
    public static let fallback = TurkeyProvinces.istanbul

    public static let storageKey = "kilit.location"
}

/// Türkiye'nin 81 ili ve il merkezlerinin koordinatları.
public enum TurkeyProvinces {
    public static let all: [PrayerLocation] = [
        PrayerLocation(name: "Adana", latitude: 37.0000, longitude: 35.3213, plate: 1),
        PrayerLocation(name: "Adıyaman", latitude: 37.7648, longitude: 38.2786, plate: 2),
        PrayerLocation(name: "Afyonkarahisar", latitude: 38.7507, longitude: 30.5567, plate: 3),
        PrayerLocation(name: "Ağrı", latitude: 39.7191, longitude: 43.0503, plate: 4),
        PrayerLocation(name: "Amasya", latitude: 40.6499, longitude: 35.8353, plate: 5),
        PrayerLocation(name: "Ankara", latitude: 39.9334, longitude: 32.8597, plate: 6),
        PrayerLocation(name: "Antalya", latitude: 36.8969, longitude: 30.7133, plate: 7),
        PrayerLocation(name: "Artvin", latitude: 41.1828, longitude: 41.8183, plate: 8),
        PrayerLocation(name: "Aydın", latitude: 37.8560, longitude: 27.8416, plate: 9),
        PrayerLocation(name: "Balıkesir", latitude: 39.6484, longitude: 27.8826, plate: 10),
        PrayerLocation(name: "Bilecik", latitude: 40.1451, longitude: 29.9799, plate: 11),
        PrayerLocation(name: "Bingöl", latitude: 38.8853, longitude: 40.4983, plate: 12),
        PrayerLocation(name: "Bitlis", latitude: 38.4006, longitude: 42.1095, plate: 13),
        PrayerLocation(name: "Bolu", latitude: 40.7392, longitude: 31.6089, plate: 14),
        PrayerLocation(name: "Burdur", latitude: 37.7203, longitude: 30.2908, plate: 15),
        PrayerLocation(name: "Bursa", latitude: 40.1885, longitude: 29.0610, plate: 16),
        PrayerLocation(name: "Çanakkale", latitude: 40.1553, longitude: 26.4142, plate: 17),
        PrayerLocation(name: "Çankırı", latitude: 40.6013, longitude: 33.6134, plate: 18),
        PrayerLocation(name: "Çorum", latitude: 40.5506, longitude: 34.9556, plate: 19),
        PrayerLocation(name: "Denizli", latitude: 37.7765, longitude: 29.0864, plate: 20),
        PrayerLocation(name: "Diyarbakır", latitude: 37.9144, longitude: 40.2306, plate: 21),
        PrayerLocation(name: "Edirne", latitude: 41.6818, longitude: 26.5623, plate: 22),
        PrayerLocation(name: "Elazığ", latitude: 38.6810, longitude: 39.2264, plate: 23),
        PrayerLocation(name: "Erzincan", latitude: 39.7500, longitude: 39.5000, plate: 24),
        PrayerLocation(name: "Erzurum", latitude: 39.9000, longitude: 41.2700, plate: 25),
        PrayerLocation(name: "Eskişehir", latitude: 39.7767, longitude: 30.5206, plate: 26),
        PrayerLocation(name: "Gaziantep", latitude: 37.0662, longitude: 37.3833, plate: 27),
        PrayerLocation(name: "Giresun", latitude: 40.9128, longitude: 38.3895, plate: 28),
        PrayerLocation(name: "Gümüşhane", latitude: 40.4386, longitude: 39.5086, plate: 29),
        PrayerLocation(name: "Hakkari", latitude: 37.5833, longitude: 43.7333, plate: 30),
        PrayerLocation(name: "Hatay", latitude: 36.2021, longitude: 36.1600, plate: 31),
        PrayerLocation(name: "Isparta", latitude: 37.7648, longitude: 30.5566, plate: 32),
        PrayerLocation(name: "Mersin", latitude: 36.8000, longitude: 34.6333, plate: 33),
        PrayerLocation(name: "İstanbul", latitude: 41.0082, longitude: 28.9784, plate: 34),
        PrayerLocation(name: "İzmir", latitude: 38.4237, longitude: 27.1428, plate: 35),
        PrayerLocation(name: "Kars", latitude: 40.6013, longitude: 43.0975, plate: 36),
        PrayerLocation(name: "Kastamonu", latitude: 41.3887, longitude: 33.7827, plate: 37),
        PrayerLocation(name: "Kayseri", latitude: 38.7312, longitude: 35.4787, plate: 38),
        PrayerLocation(name: "Kırklareli", latitude: 41.7333, longitude: 27.2167, plate: 39),
        PrayerLocation(name: "Kırşehir", latitude: 39.1425, longitude: 34.1709, plate: 40),
        PrayerLocation(name: "Kocaeli", latitude: 40.8533, longitude: 29.8815, plate: 41),
        PrayerLocation(name: "Konya", latitude: 37.8667, longitude: 32.4833, plate: 42),
        PrayerLocation(name: "Kütahya", latitude: 39.4167, longitude: 29.9833, plate: 43),
        PrayerLocation(name: "Malatya", latitude: 38.3552, longitude: 38.3095, plate: 44),
        PrayerLocation(name: "Manisa", latitude: 38.6191, longitude: 27.4289, plate: 45),
        PrayerLocation(name: "Kahramanmaraş", latitude: 37.5858, longitude: 36.9371, plate: 46),
        PrayerLocation(name: "Mardin", latitude: 37.3212, longitude: 40.7245, plate: 47),
        PrayerLocation(name: "Muğla", latitude: 37.2153, longitude: 28.3636, plate: 48),
        PrayerLocation(name: "Muş", latitude: 38.9462, longitude: 41.7539, plate: 49),
        PrayerLocation(name: "Nevşehir", latitude: 38.6939, longitude: 34.6857, plate: 50),
        PrayerLocation(name: "Niğde", latitude: 37.9667, longitude: 34.6833, plate: 51),
        PrayerLocation(name: "Ordu", latitude: 40.9839, longitude: 37.8764, plate: 52),
        PrayerLocation(name: "Rize", latitude: 41.0201, longitude: 40.5234, plate: 53),
        PrayerLocation(name: "Sakarya", latitude: 40.7569, longitude: 30.3781, plate: 54),
        PrayerLocation(name: "Samsun", latitude: 41.2928, longitude: 36.3313, plate: 55),
        PrayerLocation(name: "Siirt", latitude: 37.9333, longitude: 41.9500, plate: 56),
        PrayerLocation(name: "Sinop", latitude: 42.0231, longitude: 35.1531, plate: 57),
        PrayerLocation(name: "Sivas", latitude: 39.7477, longitude: 37.0179, plate: 58),
        PrayerLocation(name: "Tekirdağ", latitude: 40.9833, longitude: 27.5167, plate: 59),
        PrayerLocation(name: "Tokat", latitude: 40.3167, longitude: 36.5500, plate: 60),
        PrayerLocation(name: "Trabzon", latitude: 41.0015, longitude: 39.7178, plate: 61),
        PrayerLocation(name: "Tunceli", latitude: 39.1079, longitude: 39.5401, plate: 62),
        PrayerLocation(name: "Şanlıurfa", latitude: 37.1591, longitude: 38.7969, plate: 63),
        PrayerLocation(name: "Uşak", latitude: 38.6823, longitude: 29.4082, plate: 64),
        PrayerLocation(name: "Van", latitude: 38.4891, longitude: 43.4089, plate: 65),
        PrayerLocation(name: "Yozgat", latitude: 39.8181, longitude: 34.8147, plate: 66),
        PrayerLocation(name: "Zonguldak", latitude: 41.4564, longitude: 31.7987, plate: 67),
        PrayerLocation(name: "Aksaray", latitude: 38.3687, longitude: 34.0370, plate: 68),
        PrayerLocation(name: "Bayburt", latitude: 40.2552, longitude: 40.2249, plate: 69),
        PrayerLocation(name: "Karaman", latitude: 37.1759, longitude: 33.2287, plate: 70),
        PrayerLocation(name: "Kırıkkale", latitude: 39.8468, longitude: 33.5153, plate: 71),
        PrayerLocation(name: "Batman", latitude: 37.8812, longitude: 41.1351, plate: 72),
        PrayerLocation(name: "Şırnak", latitude: 37.5164, longitude: 42.4611, plate: 73),
        PrayerLocation(name: "Bartın", latitude: 41.6344, longitude: 32.3375, plate: 74),
        PrayerLocation(name: "Ardahan", latitude: 41.1105, longitude: 42.7022, plate: 75),
        PrayerLocation(name: "Iğdır", latitude: 39.9237, longitude: 44.0450, plate: 76),
        PrayerLocation(name: "Yalova", latitude: 40.6500, longitude: 29.2667, plate: 77),
        PrayerLocation(name: "Karabük", latitude: 41.2061, longitude: 32.6204, plate: 78),
        PrayerLocation(name: "Kilis", latitude: 36.7184, longitude: 37.1212, plate: 79),
        PrayerLocation(name: "Osmaniye", latitude: 37.0742, longitude: 36.2478, plate: 80),
        PrayerLocation(name: "Düzce", latitude: 40.8438, longitude: 31.1565, plate: 81),
    ]

    public static let istanbul = PrayerLocation(name: "İstanbul", latitude: 41.0082, longitude: 28.9784, plate: 34)

    /// Verilen koordinata en yakın il.
    public static func nearest(latitude: Double, longitude: Double) -> PrayerLocation {
        all.min { distanceSquared($0, latitude, longitude) < distanceSquared($1, latitude, longitude) } ?? istanbul
    }

    private static func distanceSquared(_ p: PrayerLocation, _ lat: Double, _ lng: Double) -> Double {
        let dLat = p.latitude - lat
        let dLng = (p.longitude - lng) * cos(lat * .pi / 180)
        return dLat * dLat + dLng * dLng
    }
}
