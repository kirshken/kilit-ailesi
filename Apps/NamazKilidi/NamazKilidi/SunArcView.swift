import SwiftUI
import KilitCore
import KilitDesign

/// Gökyüzü yayı: gündüz güneşin, gece ayın yay üzerindeki yeri.
struct SkyArc {
    let isDay: Bool
    let start: Date
    let end: Date
    let startLabel: String
    let endLabel: String
    /// Yay üzerinde küçük işaretle gösterilen ara vakitler.
    let marks: [Date]

    init?(now: Date, yesterday: DailyPrayerTimes?, today: DailyPrayerTimes?, tomorrow: DailyPrayerTimes?) {
        guard let today else { return nil }
        if now >= today.gunes && now < today.aksam {
            isDay = true
            start = today.gunes; end = today.aksam
            startLabel = "Güneş"; endLabel = "Akşam"
            marks = [today.ogle, today.ikindi]
        } else if now >= today.aksam, let tomorrow {
            isDay = false
            start = today.aksam; end = tomorrow.gunes
            startLabel = "Akşam"; endLabel = "Güneş"
            marks = [today.yatsi, tomorrow.imsak]
        } else if now < today.gunes, let yesterday {
            isDay = false
            start = yesterday.aksam; end = today.gunes
            startLabel = "Akşam"; endLabel = "Güneş"
            marks = [yesterday.yatsi, today.imsak]
        } else {
            return nil
        }
    }

    func fraction(_ date: Date) -> Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        return min(1, max(0, date.timeIntervalSince(start) / total))
    }
}

/// Yarım daire biçimli yay. `from`/`to` 0 (sol) ile 1 (sağ) arasıdır.
struct ArcShape: Shape {
    var from: Double = 0
    var to: Double = 1
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = radius(in: rect) + inset
        let c = CGPoint(x: rect.midX, y: rect.maxY)
        var p = Path()
        let steps = 120
        let a = max(0, min(1, from)), b = max(a, min(1, to))
        for i in 0...steps {
            let f = a + (b - a) * Double(i) / Double(steps)
            let theta = Double.pi * (1 - f)
            let pt = CGPoint(x: c.x + r * cos(theta), y: c.y - r * sin(theta))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }

    func radius(in rect: CGRect) -> CGFloat { min(rect.width / 2, rect.height) }

    static func point(_ f: Double, in rect: CGRect, inset: CGFloat = 0) -> CGPoint {
        let r = min(rect.width / 2, rect.height) + inset
        let theta = Double.pi * (1 - f)
        return CGPoint(x: rect.midX + r * cos(theta), y: rect.maxY - r * sin(theta))
    }
}

/// Ana ekranın üst kartı: sıradaki vakte geri sayım, miladi ve hicri tarih,
/// altında günün vakitlerini gösteren yatay "gün şeridi".
struct SkyCard: View {
    let now: Date
    let arc: SkyArc?
    let today: DailyPrayerTimes?
    let next: TimeSlot
    let nextDate: Date
    let dateLine: String
    let calendar: Calendar
    @Environment(\.kilitTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(next.title) vaktine kalan")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(theme.accent)
                    Text(timerInterval: now...max(now, nextDate), countsDown: true)
                        .font(.system(size: 48, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
                Spacer(minLength: Spacing.s)
                VStack(alignment: .trailing, spacing: 2) {
                    Image(systemName: (arc?.isDay ?? true) ? "sun.max.fill" : "moon.stars.fill")
                        .font(.title2)
                        .foregroundStyle(theme.sun)
                    Text(TurkishDate.time(nextDate, calendar: calendar))
                        .font(.headline)
                        .monospacedDigit()
                }
            }
            Text(dateLine)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let today {
                DayBand(now: now, times: today, calendar: calendar)
            }
        }
        .padding(Spacing.m + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.card, in: RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous).stroke(theme.track.opacity(0.6), lineWidth: 0.5))
        .accessibilityElement(children: .combine)
    }
}

/// Günün 24 saatini yatay bir şerit olarak gösterir: gece, sabah, gündüz ve akşam bölümleri;
/// şu anki zaman küçük bir güneş ya da ay işaretiyle.
struct DayBand: View {
    let now: Date
    let times: DailyPrayerTimes
    let calendar: Calendar
    @Environment(\.kilitTheme) private var theme

    private func x(_ date: Date) -> Double {
        let start = calendar.startOfDay(for: now)
        return min(1, max(0, date.timeIntervalSince(start) / 86_400))
    }

    var body: some View {
        let bounds: [Double] = [0, x(times.imsak), x(times.gunes), x(times.ogle), x(times.ikindi), x(times.aksam), x(times.yatsi), 1]
        let colors: [Color] = [
            theme.track, theme.accent.opacity(0.35), theme.sun.opacity(0.35), theme.sun.opacity(0.6),
            theme.sun.opacity(0.4), theme.accent.opacity(0.35), theme.track,
        ]
        let nowX = x(now)
        let isDay = now >= times.gunes && now < times.aksam
        VStack(spacing: 6) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in
                            Rectangle().fill(colors[i]).frame(width: max(0, w * (bounds[i + 1] - bounds[i])))
                        }
                    }
                    .frame(height: 12)
                    .clipShape(Capsule())
                    ZStack {
                        Circle().fill(theme.card).frame(width: 26, height: 26)
                        Image(systemName: isDay ? "sun.max.fill" : "moon.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.sun)
                    }
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                    .offset(x: max(0, min(w - 26, w * nowX - 13)))
                }
                .frame(height: 26)
            }
            .frame(height: 26)
            HStack {
                ForEach(["00", "06", "12", "18", "24"], id: \.self) { h in
                    Text(h)
                    if h != "24" { Spacer() }
                }
            }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }
}
