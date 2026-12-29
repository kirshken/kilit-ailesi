import Foundation

/// Hicri tarih. Diyanet'in takvimiyle örtüşen Ümmülkurâ takvimi kullanılır
/// (2026 sonu ve 2027 için Diyanet'in açıkladığı dini günlerle karşılaştırıldı).
public struct HijriDate: Hashable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public static let monthNames = [L("Muharrem"), L("Safer"), L("Rebiülevvel"), L("Rebiülahir"), L("Cemaziyelevvel"), L("Cemaziyelahir"),
                                    L("Recep"), L("Şaban"), L("Ramazan"), L("Şevval"), L("Zilkade"), L("Zilhicce")]

    public var monthName: String { (1...12).contains(month) ? Self.monthNames[month - 1] : "" }

    /// Ör. "19 Recep 1448"
    public var text: String {
        AppLanguage.code.hasPrefix("zh") ? "\(year)年\(monthName)\(day)日" : "\(day) \(monthName) \(year)"
    }

    /// Verilen miladi günün hicri karşılığı (gün değişimi gece yarısı kabul edilir).
    public init?(_ day: DayKey) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(identifier: "UTC")!
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = TimeZone(identifier: "UTC")!
        guard let noon = gregorian.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) else { return nil }
        let c = hijri.dateComponents([.year, .month, .day], from: noon)
        guard let y = c.year, let m = c.month, let d = c.day else { return nil }
        self.year = y; self.month = m; self.day = d
    }

    public init(year: Int, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }
}

/// Dini gün ve geceler. Kandiller, gecesi idrak edilen günün miladi tarihiyle verilir.
public struct ReligiousDay: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case kandil, ramazan, bayram, arefe, takvim }

    public let name: String
    public let kind: Kind
    public let day: DayKey
    public let hijri: HijriDate

    public var id: String { "\(name)-\(day)" }
}

public enum ReligiousCalendar {
    /// `from` gününden itibaren `days` gün içindeki dini gün ve geceler, tarih sırasıyla.
    public static func upcoming(from start: DayKey, days: Int = 370, calendar: Calendar) -> [ReligiousDay] {
        var result: [ReligiousDay] = []
        // Regaib için 1 Recep'ten önceki birkaç güne de bakmak gerekir.
        let scanStart = start.adding(days: -7, calendar: calendar) ?? start
        var all: [(DayKey, HijriDate)] = []
        for offset in 0..<(days + 14) {
            guard let d = scanStart.adding(days: offset, calendar: calendar), let h = HijriDate(d) else { continue }
            all.append((d, h))
        }
        for (index, (day, h)) in all.enumerated() {
            func add(_ name: String, _ kind: ReligiousDay.Kind) {
                result.append(ReligiousDay(name: name, kind: kind, day: day, hijri: h))
            }
            switch (h.month, h.day) {
            case (7, 1): add(L("Üç Ayların Başlangıcı"), .takvim)
            case (7, 26): add(L("Miraç Kandili"), .kandil)
            case (8, 14): add(L("Berat Kandili"), .kandil)
            case (9, 1): add(L("Ramazan Başlangıcı"), .ramazan)
            case (9, 26): add(L("Kadir Gecesi"), .kandil)
            case (10, 1): add(L("Ramazan Bayramı"), .bayram)
            case (12, 9): add(L("Kurban Bayramı Arefesi"), .arefe)
            case (12, 10): add(L("Kurban Bayramı"), .bayram)
            case (1, 1): add(L("Hicri Yılbaşı"), .takvim)
            case (1, 10): add(L("Aşure Günü"), .takvim)
            case (3, 11): add(L("Mevlid Kandili"), .kandil)
            default: break
            }
            // Ramazan Bayramı arefesi: Şevval'in ilk gününden önceki gün.
            if index + 1 < all.count, all[index + 1].1.month == 10, all[index + 1].1.day == 1 {
                add(L("Ramazan Bayramı Arefesi"), .arefe)
            }
            // Regaib Kandili: Recep'in ilk cumasından önceki perşembe gecesi.
            if index + 1 < all.count {
                let next = all[index + 1]
                let weekday = calendar.component(.weekday, from: next.0.startDate(calendar: calendar) ?? Date())
                let nextIsFirstFridayOfRecep = weekday == 6 && next.1.month == 7 && next.1.day <= 7
                if nextIsFirstFridayOfRecep { add(L("Regaib Kandili"), .kandil) }
            }
        }
        return result.filter { $0.day >= start }.sorted { $0.day < $1.day }
    }
}

/// Kâbe yönü ve uzaklığı.
public enum Qibla {
    public static let kaabaLatitude = 21.4225
    public static let kaabaLongitude = 39.8262

    /// Gerçek kuzeye göre derece (0–360), büyük daire rotası.
    public static func bearing(latitude: Double, longitude: Double) -> Double {
        let p1 = latitude * .pi / 180, p2 = kaabaLatitude * .pi / 180
        let dl = (kaabaLongitude - longitude) * .pi / 180
        let y = sin(dl)
        let x = cos(p1) * tan(p2) - sin(p1) * cos(dl)
        let deg = atan2(y, x) * 180 / .pi
        return (deg + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Kıbleye dönmek için gereken açı: artı sağa, eksi sola (-180...180).
    /// `heading` telefonun üst kenarının gerçek kuzeye göre baktığı yön.
    public static func turn(heading: Double, bearing: Double) -> Double {
        let d = (bearing - heading).truncatingRemainder(dividingBy: 360)
        return d > 180 ? d - 360 : (d <= -180 ? d + 360 : d)
    }

    /// Pusulanın bildirdiği olası sapmaya göre ne kadar güvenilir olduğu.
    public enum CompassQuality: Hashable, Sendable {
        /// "Kıbleye dönüksünüz" denebilir.
        case precise
        /// Yön gösterilir ama yaklaşık olduğu söylenir.
        case approximate
        case unusable
    }

    public static func quality(error: Double) -> CompassQuality {
        guard error >= 0 else { return .unusable }
        return error <= 10 ? .precise : (error <= 20 ? .approximate : .unusable)
    }

    /// Ekranı yukarı bakan telefonun yatayla açısı (0 = yere paralel, 90 = dik).
    /// `gravityZ`: yerçekiminin ekrana dik bileşeni; telefon düz yatarken -1.
    public static func tilt(gravityZ: Double) -> Double {
        acos(min(1, max(-1, -gravityZ))) * 180 / .pi
    }

    /// Pusula için fazla eğik mi? Sınırda yanıp sönmesin diye 40°'de başlar, 30°'de biter.
    public static func isTooTilted(_ tilt: Double, wasTilted: Bool) -> Bool {
        tilt > (wasTilted ? 30 : 40)
    }

    /// Telefonun üst kenarının yatay düzlemdeki yönü (saat yönünde, 0–360), jiroskopun rastgele
    /// başlangıcına göre. `m21`, `m22`: CMRotationMatrix'te telefonun y ekseninin yatay bileşenleri.
    public static func yaw(m21: Double, m22: Double) -> Double { normalized(-atan2(m22, m21) * 180 / .pi) }

    public static func normalized(_ degrees: Double) -> Double {
        let d = degrees.truncatingRemainder(dividingBy: 360)
        return d < 0 ? d + 360 : d
    }

    /// Kilometre cinsinden uzaklık.
    public static func distanceKm(latitude: Double, longitude: Double) -> Double {
        let r = 6371.0
        let p1 = latitude * .pi / 180, p2 = kaabaLatitude * .pi / 180
        let dp = p2 - p1, dl = (kaabaLongitude - longitude) * .pi / 180
        let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * r * asin(min(1, sqrt(a)))
    }
}
