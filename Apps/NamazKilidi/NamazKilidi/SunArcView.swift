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

/// Ana ekranın üst kartı: yay, sıradaki vakte geri sayım, miladi ve hicri tarih.
struct SkyCard: View {
    let now: Date
    let arc: SkyArc?
    let next: TimeSlot
    let nextDate: Date
    let dateLine: String
    let calendar: Calendar
    @Environment(\.kilitTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                if let arc {
                    arcLayer(arc)
                        .padding(.horizontal, 30)
                        .padding(.top, 26)
                }
                VStack(spacing: 6) {
                    Text("\(next.title.uppercased(with: Locale(identifier: "tr_TR"))) VAKTİNE")
                        .font(.caption.weight(.semibold))
                        .tracking(3)
                        .foregroundStyle(theme.accent)
                    Text(timerInterval: now...max(now, nextDate), countsDown: true)
                        .font(.system(size: 54, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    Text(dateLine)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.bottom, 26)
            }
            .frame(height: 230)

            if let arc {
                HStack {
                    Text("\(arc.startLabel) \(TurkishDate.time(arc.start, calendar: calendar))")
                    Spacer()
                    Text("\(arc.endLabel) \(TurkishDate.time(arc.end, calendar: calendar))")
                }
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.s + 4)
            }
        }
        .background(theme.card, in: RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous).stroke(theme.track.opacity(0.6), lineWidth: 0.5))
        .accessibilityElement(children: .combine)
    }

    private func arcLayer(_ arc: SkyArc) -> some View {
        let f = arc.fraction(now)
        return GeometryReader { geo in
            let rect = CGRect(origin: .zero, size: geo.size)
            ZStack {
                ArcShape()
                    .stroke(theme.track, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                ArcShape(from: 0, to: f)
                    .stroke(theme.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                ForEach(arc.marks.indices, id: \.self) { i in
                    let mf = arc.fraction(arc.marks[i])
                    ArcShape(from: max(0, mf - 0.012), to: min(1, mf + 0.012), inset: 13)
                        .stroke(theme.sun.opacity(0.8), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                let pos = ArcShape.point(f, in: rect)
                ZStack {
                    Circle().fill(theme.sun.opacity(0.25)).frame(width: 34, height: 34)
                    if arc.isDay {
                        Circle().fill(theme.sun).frame(width: 20, height: 20)
                    } else {
                        Image(systemName: "moon.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.sun)
                    }
                }
                .position(pos)
            }
        }
    }
}
