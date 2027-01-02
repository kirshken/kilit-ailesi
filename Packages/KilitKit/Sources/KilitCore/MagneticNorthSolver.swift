import Foundation

/// Telefonla birlikte dönen mıknatıslanmayı (kılıf, telefonun kendisi) ayıklayıp manyetik kuzeyi bulur.
///
/// Her ölçümde: `sensör = R · dünyaAlanı + telefonunAlanı`. `R` jiroskoptan bilinir. Telefon dönünce
/// dünya alanı sensöre göre döner, telefonunki sabit kalır; ikisi en küçük karelerle ayrılır.
/// Çevrede sabit duran demir ya da mıknatıs ayıklanamaz; onu `horizontal` ve `residual` ele verir.
public struct MagneticNorthSolver: Sendable {
    public struct Solution: Sendable, Equatable {
        /// Manyetik kuzeyin jiroskop çerçevesindeki yönü (`Qibla.yaw` ile aynı ölçek).
        public let northYaw: Double
        /// Bulunan alanın yatay şiddeti (µT). Türkiye'de 25 dolayında olmalı.
        public let horizontal: Double
        /// Ölçümlerin çözüme uymama miktarı (µT).
        public let residual: Double
        /// Telefonun ne kadar döndüğü: 0 = hiç, 1 = her yöne eşit.
        public let coverage: Double
    }

    struct Sample { let rotation: [[Double]]; let field: [Double]; let yaw: Double }

    private(set) var samples: [Sample] = []
    private let limit = 240

    public init() {}

    public var count: Int { samples.count }

    /// `rotation`: CMRotationMatrix satırları (dünya → telefon). `field`: ham manyetik ölçüm (µT).
    /// Aynı duruşta biriken ölçümler sonucu çekmesin diye yalnızca duruş 3° değişince eklenir.
    @discardableResult
    public mutating func add(rotation: [[Double]], field: [Double]) -> Bool {
        if let last = samples.last {
            let trace = (0..<3).reduce(0.0) { sum, i in sum + (0..<3).reduce(0.0) { $0 + rotation[i][$1] * last.rotation[i][$1] } }
            let angle = acos(min(1, max(-1, (trace - 1) / 2))) * 180 / .pi
            guard angle >= 3 else { return false }
        }
        samples.append(Sample(rotation: rotation, field: field, yaw: Qibla.yaw(m21: rotation[1][0], m22: rotation[1][1])))
        if samples.count > limit { samples.removeFirst(samples.count - limit) }
        return true
    }

    public mutating func reset() { samples.removeAll() }

    public func solve() -> Solution? {
        guard samples.count >= 20 else { return nil }
        // Bilinmeyenler: dünya alanı (0-2), telefonun alanı (3-5).
        var a = [[Double]](repeating: [Double](repeating: 0, count: 7), count: 6)
        for s in samples {
            for axis in 0..<3 {
                var row = [Double](repeating: 0, count: 6)
                for k in 0..<3 { row[k] = s.rotation[axis][k] }
                row[3 + axis] = 1
                for i in 0..<6 {
                    for j in 0..<6 { a[i][j] += row[i] * row[j] }
                    a[i][6] += row[i] * s.field[axis]
                }
            }
        }
        // Telefon hiç eğilmediyse dikey bileşenler ayrılamaz; küçük terim çözümü yine de tanımlı tutar.
        for i in 0..<6 { a[i][i] += 1e-6 * Double(samples.count) }
        guard let x = Self.eliminate(a) else { return nil }

        var squares = 0.0
        for s in samples {
            for axis in 0..<3 {
                let e = (0..<3).reduce(x[3 + axis]) { $0 + s.rotation[axis][$1] * x[$1] } - s.field[axis]
                squares += e * e
            }
        }
        let n = Double(samples.count)
        let c = samples.reduce(0.0) { $0 + cos($1.yaw * .pi / 180) } / n
        let d = samples.reduce(0.0) { $0 + sin($1.yaw * .pi / 180) } / n
        return Solution(northYaw: Qibla.yaw(m21: x[0], m22: x[1]),
                        horizontal: (x[0] * x[0] + x[1] * x[1]).squareRoot(),
                        residual: (squares / (3 * n)).squareRoot(),
                        coverage: 1 - (c * c + d * d).squareRoot())
    }

    private static func eliminate(_ matrix: [[Double]]) -> [Double]? {
        var a = matrix
        let n = a.count
        for i in 0..<n {
            guard let p = (i..<n).max(by: { abs(a[$0][i]) < abs(a[$1][i]) }), abs(a[p][i]) > 1e-12 else { return nil }
            a.swapAt(i, p)
            for r in 0..<n where r != i {
                let f = a[r][i] / a[i][i]
                for c in i...n { a[r][c] -= f * a[i][c] }
            }
        }
        return (0..<n).map { a[$0][n] / a[$0][$0] }
    }
}
