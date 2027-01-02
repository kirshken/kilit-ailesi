import Foundation

/// Güneş'in gökyüzündeki yeri; pusuladan bağımsız yön kontrolü için.
public enum SunPosition {
    /// `azimuth`: gerçek kuzeyden saat yönünde. `altitude`: ufuktan yükseklik (derece).
    public static func at(_ date: Date, latitude: Double, longitude: Double) -> (azimuth: Double, altitude: Double) {
        let rad = Double.pi / 180
        let days = date.timeIntervalSince1970 / 86400
        let sun = DiyanetCalculator.solar(days + 2440587.5)
        let minutes = (days - days.rounded(.down)) * 1440
        let hour = ((minutes + sun.equationOfTime + 4 * longitude) / 4 - 180) * rad
        let lat = latitude * rad, dec = sun.declination * rad
        let altitude = asin(sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(hour))
        let azimuth = atan2(-sin(hour) * cos(dec), sin(dec) * cos(lat) - cos(dec) * sin(lat) * cos(hour))
        return (Qibla.normalized(azimuth / rad), altitude / rad)
    }

    /// Alçakta bina ve tepe örter; çok yüksekte gölge kısalır, yönü seçilmez.
    public static func isUsable(altitude: Double) -> Bool { (5...60).contains(altitude) }
}

/// iPhone pusulası metal ya da mıknatıs yanında da küçük sapma bildirebiliyor.
/// Bu yüzden ölçülen alan, o yerde olması gerekenle ayrıca karşılaştırılır.
/// Sonuç yalnızca uyarıdır, oku gizletmez: o sırada yön `HeadingAnchor` ile ya da iOS'tan gelir.
///
/// Sınırı: alanın şiddetini ve eğimini değiştirmeden yönünü çeviren, telefon gezdirilince de değişmeyen
/// bir bozulma buradan görünmez. O yüzden kesin söz yalnızca Güneş ya da harita kontrolünden sonra verilir.
public enum CompassHealth {
    public enum Problem: Hashable, Sendable {
        /// Alan burada olması gerekenden çok güçlü ya da zayıf.
        case strength
        /// Alanın yere eğimi yanlış.
        case inclination
        /// Alandan hesaplanan yön, ham ölçümden hesaplananla uyuşmuyor.
        case disagreement
        /// Telefon hareket ettikçe kuzey yer değiştiriyor: yakında metal var.
        case unsteady
    }

    /// Pusula yönü ile jiroskop yönü arasındaki fark temiz alanda sabit kalır.
    public static func isSteady(offsets: [Double]) -> Bool {
        guard let first = offsets.first else { return true }
        let d = offsets.map { Qibla.turn(heading: first, bearing: $0) }
        return d.max()! - d.min()! <= 20
    }

    /// Alandan doğrudan hesaplanan manyetik yön ve eğim. Eksenler telefonun; `up` yerçekiminin tersi.
    public static func measure(field b: [Double], up: [Double]) -> (heading: Double, inclination: Double, total: Double)? {
        func cross(_ u: [Double], _ v: [Double]) -> [Double] {
            [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]]
        }
        func length(_ v: [Double]) -> Double { (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).squareRoot() }
        let total = length(b), l = length(up)
        guard total > 0.1, l > 0.1 else { return nil }
        let u = up.map { $0 / l }, east = cross(b, u), horizontal = length(east)
        guard horizontal > 0.1 else { return nil }
        let north = cross(u, east)
        let down = -(b[0] * u[0] + b[1] * u[1] + b[2] * u[2])
        return (Qibla.normalized(atan2(east[1], north[1]) * 180 / .pi), atan2(down, horizontal) * 180 / .pi, total)
    }

    /// `solved`: ham ölçümden ayrıca bulunan gerçek yön ve yatay alan.
    /// `wasBad`: sınırda yanıp sönmesin diye düzelmiş saymak daha sıkıdır.
    public static func problem(field: [Double], up: [Double], expected: MagneticModel.Field,
                               solved: (heading: Double, horizontal: Double)? = nil, wasBad: Bool = false) -> Problem? {
        guard let m = measure(field: field, up: up) else { return .strength }
        if abs(m.total / expected.total - 1) > (wasBad ? 0.2 : 0.25) { return .strength }
        if let solved, abs(solved.horizontal / expected.horizontal - 1) > (wasBad ? 0.2 : 0.25) { return .strength }
        if abs(m.inclination - expected.inclination) > (wasBad ? 14 : 18) { return .inclination }
        let limit = wasBad ? 15.0 : 20.0
        if let solved, abs(Qibla.turn(heading: solved.heading, bearing: m.heading + expected.declination)) > limit { return .disagreement }
        return nil
    }

    /// Alan yönü ondan hesaplayacak kadar sağlıklı mı? Uyarı sınırından daha sıkıdır.
    public static func canAnchor(total: Double, inclination: Double, expected: MagneticModel.Field) -> Bool {
        abs(total / expected.total - 1) <= 0.15 && abs(inclination - expected.inclination) <= 12
    }

    /// Ham ölçüm çözümü ancak telefon yeterince döndüyse ve ölçümler tutarlıysa kullanılır.
    public static func isUsable(_ s: MagneticNorthSolver.Solution) -> Bool { s.coverage >= 0.4 && s.residual <= 5 }

    /// Güneş ya da harita kontrolü pusulayla bu kadar yakınsa uyuşuyor sayılır (derece).
    public static let agreement = 15.0
}
