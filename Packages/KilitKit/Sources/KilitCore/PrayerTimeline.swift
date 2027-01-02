import Foundation

/// İki vakit arasındaki dilim: başladığı an ve beklenen sıradaki vakit.
public struct PrayerSpan: Hashable, Sendable {
    public let start: Date
    public let next: NotifySlot
    public let end: Date
    /// Sıradaki vaktin ait olduğu günün bütün vakitleri.
    public let day: DailyPrayerTimes
}

/// Widget'ın zaman çizelgesi: her vakit girdiğinde bir sonrakine geçilir.
public enum PrayerTimeline {
    /// `now` anını içeren dilimden başlayarak sıradaki dilimler. İlk dilimin başlangıcı
    /// bilinsin diye `days` dünü de içermelidir.
    public static func spans(days: [DailyPrayerTimes], now: Date, limit: Int) -> [PrayerSpan] {
        let moments = days.flatMap { day in NotifySlot.allCases.map { (slot: $0, date: $0.date(in: day), day: day) } }
            .sorted { $0.date < $1.date }
        let spans = zip(moments, moments.dropFirst()).compactMap { from, to in
            to.date > now ? PrayerSpan(start: from.date, next: to.slot, end: to.date, day: to.day) : nil
        }
        return Array(spans.prefix(max(0, limit)))
    }
}
