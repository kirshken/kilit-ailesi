import Foundation

/// Yönü sağlıklı manyetik alandan bulur, aradaki dönüşü jiroskopla izler.
///
/// iOS'un yönü metal yanında şaşınca, telefon oradan uzaklaştıktan sonra da bir süre şaşık kalıyor (kayıtta
/// 10 saniyede 17°'den 9°'ye indi) ve bunu bildirmiyor. Burada yalnızca alan sağlıklıyken alınan ölçümler
/// sayılır; alan bozulunca son sağlam değer kısa süre korunur.
public struct HeadingAnchor: Sendable {
    /// Ortancası alınan süre ve en az ölçüm.
    static let window = 4.0, minimumSpan = 1.5, minimumCount = 4
    /// Ölçümlerin ortancadan olağan sapması bundan büyükse alan oturmamıştır (derece).
    static let spread = 6.0
    /// Jiroskop yavaşça kaydığı için eski değer bundan uzun kullanılmaz (saniye).
    static let lifetime = 60.0

    private var samples: [(time: Double, offset: Double)] = []
    /// Gerçek kuzeye göre yön ile jiroskop yönü arasındaki fark.
    public private(set) var offset: Double?
    private var updatedAt = 0.0
    /// Alanın şiddeti ve eğimi doğru ama gösterdiği yön yerinde durmuyor.
    public private(set) var isUnsteady = false

    public init() {}

    public mutating func reset() { self = HeadingAnchor() }

    /// `heading`: alandan hesaplanan gerçek yön. `yaw`: aynı andaki jiroskop yönü. `time`: saniye.
    public mutating func add(time: Double, heading: Double, yaw: Double, isHealthy: Bool) {
        guard isHealthy else {
            samples.removeAll()
            isUnsteady = false
            return
        }
        samples.append((time, Qibla.normalized(heading - yaw)))
        samples.removeAll { time - $0.time > Self.window }
        guard samples.count >= Self.minimumCount, let first = samples.first, time - first.time >= Self.minimumSpan else { return }
        func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
        let turns = samples.map { Qibla.turn(heading: first.offset, bearing: $0.offset) }
        let middle = median(turns)
        isUnsteady = median(turns.map { abs($0 - middle) }) > Self.spread
        guard !isUnsteady else { return }
        offset = Qibla.normalized(first.offset + middle)
        updatedAt = time
    }

    /// `isLive`: değer az önce ölçüldü; değilse jiroskopla korunuyor. Güvenilir değer yoksa `nil`.
    public func heading(yaw: Double, time: Double) -> (heading: Double, isLive: Bool)? {
        guard let offset, time - updatedAt <= Self.lifetime else { return nil }
        return (Qibla.normalized(yaw + offset), time - updatedAt <= 2)
    }
}
