/// Uygulamanın yaş sınırı ve Apple'ın verdiği yaş aralığının bu sınıra göre okunması.
public enum AgeLimit {
    public static let minimum = 13

    public enum Result: Hashable, Sendable { case oldEnough, tooYoung, unknown }

    /// Apple yalnızca istenen eşiğe göre aralık verir: üst sınır 13'ü geçmiyorsa kişi 13 yaşından küçüktür.
    public static func evaluate(lower: Int?, upper: Int?) -> Result {
        if let lower, lower >= minimum { return .oldEnough }
        if let upper, upper <= minimum { return .tooYoung }
        return .unknown
    }
}
