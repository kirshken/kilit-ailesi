import Foundation

/// Dünya Manyetik Modeli WMM2025 (NOAA/NCEI ve British Geological Survey, kamu malı):
/// bir yerde manyetik alanın ne olması gerektiğini verir. Pusulanın ölçtüğü alan bundan
/// çok farklıysa çevrede metal ya da mıknatıs vardır. Model 2030'a kadar geçerlidir;
/// sonrasında alan şiddeti yılda binde birkaç değiştiğinden denetim için yine yeterlidir.
public enum MagneticModel {
    public struct Field: Sendable, Equatable {
        /// Manyetik kuzeyin gerçek kuzeyden farkı (derece, doğu artı).
        public let declination: Double
        /// Alanın yataydan aşağı eğimi (derece).
        public let inclination: Double
        /// Yatay ve toplam şiddet (µT).
        public let horizontal: Double
        public let total: Double
    }

    public static func field(latitude: Double, longitude: Double, altitudeKm: Double = 0, date: Date) -> Field {
        field(latitude: latitude, longitude: longitude, altitudeKm: altitudeKm,
              year: 2025 + date.timeIntervalSince1970.advanced(by: -1_735_689_600) / (365.25 * 86400))
    }

    static func field(latitude: Double, longitude: Double, altitudeKm: Double, year: Double) -> Field {
        // Kutupta boylam tanımsız; bölme sıfıra düşmesin.
        let phi = min(89.999, max(-89.999, latitude)) * .pi / 180, lambda = longitude * .pi / 180
        let a = 6378.137, f = 1 / 298.257223563, e2 = f * (2 - f)
        let rc = a / (1 - e2 * sin(phi) * sin(phi)).squareRoot()
        let p = (rc + altitudeKm) * cos(phi), z = (rc * (1 - e2) + altitudeKm) * sin(phi)
        let r = (p * p + z * z).squareRoot(), s = z / r, c = p / r
        let geocentric = asin(s), t = year - 2025

        // Schmidt yarı normalize Legendre fonksiyonları.
        var P = [[Double]](repeating: [Double](repeating: 0, count: 13), count: 13)
        P[0][0] = 1
        for n in 1...12 {
            for m in 0...n {
                if n == m {
                    P[n][n] = c * P[n - 1][n - 1] * (n == 1 ? 1 : (Double(2 * n - 1) / Double(2 * n)).squareRoot())
                } else {
                    let below = n >= 2 ? Double((n - 1) * (n - 1) - m * m).squareRoot() * P[n - 2][m] : 0
                    P[n][m] = (Double(2 * n - 1) * s * P[n - 1][m] - below) / Double(n * n - m * m).squareRoot()
                }
            }
        }
        var x = 0.0, y = 0.0, down = 0.0
        for k in coefficients {
            let n = Int(k[0]), m = Int(k[1])
            let g = k[2] + t * k[4], h = k[3] + t * k[5]
            let ratio = pow(6371.2 / r, Double(n + 2))
            let cosM = cos(Double(m) * lambda), sinM = sin(Double(m) * lambda)
            let slope = (Double(n * n - m * m).squareRoot() * P[n - 1][m] - Double(n) * s * P[n][m]) / c
            x -= ratio * (g * cosM + h * sinM) * slope
            y += ratio * Double(m) * (g * sinM - h * cosM) * P[n][m] / c
            down -= Double(n + 1) * ratio * (g * cosM + h * sinM) * P[n][m]
        }
        let d = geocentric - phi
        let north = x * cos(d) - down * sin(d), vertical = x * sin(d) + down * cos(d)
        let horizontal = (north * north + y * y).squareRoot()
        return Field(declination: atan2(y, north) * 180 / .pi, inclination: atan2(vertical, horizontal) * 180 / .pi,
                     horizontal: horizontal / 1000,
                     total: (horizontal * horizontal + vertical * vertical).squareRoot() / 1000)
    }

    private static let coefficients: [[Double]] = table.split(separator: "\n").map { $0.split(separator: " ").compactMap { Double($0) } }

    /// n m g h ġ ḣ (nT, nT/yıl) — WMM2025.COF
    private static let table = """
    1 0 -29351.8 0.0 12.0 0.0
    1 1 -1410.8 4545.4 9.7 -21.5
    2 0 -2556.6 0.0 -11.6 0.0
    2 1 2951.1 -3133.6 -5.2 -27.7
    2 2 1649.3 -815.1 -8.0 -12.1
    3 0 1361.0 0.0 -1.3 0.0
    3 1 -2404.1 -56.6 -4.2 4.0
    3 2 1243.8 237.5 0.4 -0.3
    3 3 453.6 -549.5 -15.6 -4.1
    4 0 895.0 0.0 -1.6 0.0
    4 1 799.5 278.6 -2.4 -1.1
    4 2 55.7 -133.9 -6.0 4.1
    4 3 -281.1 212.0 5.6 1.6
    4 4 12.1 -375.6 -7.0 -4.4
    5 0 -233.2 0.0 0.6 0.0
    5 1 368.9 45.4 1.4 -0.5
    5 2 187.2 220.2 0.0 2.2
    5 3 -138.7 -122.9 0.6 0.4
    5 4 -142.0 43.0 2.2 1.7
    5 5 20.9 106.1 0.9 1.9
    6 0 64.4 0.0 -0.2 0.0
    6 1 63.8 -18.4 -0.4 0.3
    6 2 76.9 16.8 0.9 -1.6
    6 3 -115.7 48.8 1.2 -0.4
    6 4 -40.9 -59.8 -0.9 0.9
    6 5 14.9 10.9 0.3 0.7
    6 6 -60.7 72.7 0.9 0.9
    7 0 79.5 0.0 -0.0 0.0
    7 1 -77.0 -48.9 -0.1 0.6
    7 2 -8.8 -14.4 -0.1 0.5
    7 3 59.3 -1.0 0.5 -0.8
    7 4 15.8 23.4 -0.1 0.0
    7 5 2.5 -7.4 -0.8 -1.0
    7 6 -11.1 -25.1 -0.8 0.6
    7 7 14.2 -2.3 0.8 -0.2
    8 0 23.2 0.0 -0.1 0.0
    8 1 10.8 7.1 0.2 -0.2
    8 2 -17.5 -12.6 0.0 0.5
    8 3 2.0 11.4 0.5 -0.4
    8 4 -21.7 -9.7 -0.1 0.4
    8 5 16.9 12.7 0.3 -0.5
    8 6 15.0 0.7 0.2 -0.6
    8 7 -16.8 -5.2 -0.0 0.3
    8 8 0.9 3.9 0.2 0.2
    9 0 4.6 0.0 -0.0 0.0
    9 1 7.8 -24.8 -0.1 -0.3
    9 2 3.0 12.2 0.1 0.3
    9 3 -0.2 8.3 0.3 -0.3
    9 4 -2.5 -3.3 -0.3 0.3
    9 5 -13.1 -5.2 0.0 0.2
    9 6 2.4 7.2 0.3 -0.1
    9 7 8.6 -0.6 -0.1 -0.2
    9 8 -8.7 0.8 0.1 0.4
    9 9 -12.9 10.0 -0.1 0.1
    10 0 -1.3 0.0 0.1 0.0
    10 1 -6.4 3.3 0.0 0.0
    10 2 0.2 0.0 0.1 -0.0
    10 3 2.0 2.4 0.1 -0.2
    10 4 -1.0 5.3 -0.0 0.1
    10 5 -0.6 -9.1 -0.3 -0.1
    10 6 -0.9 0.4 0.0 0.1
    10 7 1.5 -4.2 -0.1 0.0
    10 8 0.9 -3.8 -0.1 -0.1
    10 9 -2.7 0.9 -0.0 0.2
    10 10 -3.9 -9.1 -0.0 -0.0
    11 0 2.9 0.0 0.0 0.0
    11 1 -1.5 0.0 -0.0 -0.0
    11 2 -2.5 2.9 0.0 0.1
    11 3 2.4 -0.6 0.0 -0.0
    11 4 -0.6 0.2 0.0 0.1
    11 5 -0.1 0.5 -0.1 -0.0
    11 6 -0.6 -0.3 0.0 -0.0
    11 7 -0.1 -1.2 -0.0 0.1
    11 8 1.1 -1.7 -0.1 -0.0
    11 9 -1.0 -2.9 -0.1 0.0
    11 10 -0.2 -1.8 -0.1 0.0
    11 11 2.6 -2.3 -0.1 0.0
    12 0 -2.0 0.0 0.0 0.0
    12 1 -0.2 -1.3 0.0 -0.0
    12 2 0.3 0.7 -0.0 0.0
    12 3 1.2 1.0 -0.0 -0.1
    12 4 -1.3 -1.4 -0.0 0.1
    12 5 0.6 -0.0 -0.0 -0.0
    12 6 0.6 0.6 0.1 -0.0
    12 7 0.5 -0.1 -0.0 -0.0
    12 8 -0.1 0.8 0.0 0.0
    12 9 -0.4 0.1 0.0 -0.0
    12 10 -0.2 -1.0 -0.1 -0.0
    12 11 -1.3 0.1 -0.0 0.0
    12 12 -0.7 0.2 -0.1 -0.1
    """
}
