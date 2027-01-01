import SwiftUI
import KilitCore
import KilitDesign

/// Önümüzdeki bir yılın dini gün ve geceleri, kalan gün sayısıyla. Sıradaki gün başlıkta durur.
struct ReligiousDaysView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let days = model.religiousDays()
        let next = days.first
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SkyBanner(color: next?.kind.color ?? Sky.night) {
                    if let next {
                        Text(remaining(next.day))
                            .font(.custom("Schibsted Grotesk", fixedSize: 76).weight(.heavy))
                            .tracking(-1)
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                        Text(next.name).font(.sky(24, .heavy, relativeTo: .title2))
                        Text(date(next))
                    }
                    Text(L("Bugün \(model.hijriToday)"))
                        .font(.sky(16, relativeTo: .callout))
                        .padding(.top, 14)
                }
                ForEach(days.dropFirst()) { row($0) }
                Text(L("Tarihler Diyanet'in kullandığı hicri takvime göre hesaplanır. Kandiller, o günün akşamından itibaren idrak edilir."))
                    .font(.sky(14, relativeTo: .footnote))
                    .foregroundStyle(.secondary)
                    .padding(22)
            }
        }
        .skyPage(L("Dini Günler ve Geceler"), color: next?.kind.color ?? Sky.night)
    }

    private func row(_ item: ReligiousDay) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.lines(3)) {
                Text(item.name).font(.sky(19, .bold, relativeTo: .title3))
                Text(date(item)).font(.sky(15, relativeTo: .subheadline)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text(remaining(item.day)).font(.sky(17, .heavy)).lineLimit(1)
        }
        .padding(.leading, 26)
        .padding(.trailing, 22)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
        .overlay(alignment: .leading) { Rectangle().fill(item.kind.markColor).frame(width: 8) }
        .accessibilityElement(children: .combine)
    }

    private func date(_ item: ReligiousDay) -> String {
        "\(TurkishDate.short(item.day, calendar: model.calendar)), \(item.hijri.text)"
    }

    private func remaining(_ day: DayKey) -> String {
        guard let a = model.today.startDate(calendar: model.calendar),
              let b = day.startDate(calendar: model.calendar) else { return "" }
        let n = model.calendar.dateComponents([.day], from: a, to: b).day ?? 0
        return n == 0 ? L("Bugün") : n == 1 ? L("Yarın") : L("\(n) gün")
    }
}

private extension ReligiousDay.Kind {
    var color: Color {
        switch self {
        case .kandil: return Sky.night
        case .ramazan: return Sky.late
        case .bayram: return Sky.amber
        case .arefe: return Sky.sunset
        case .takvim: return Sky.day
        }
    }

    /// Koyu temada gece renkleri zeminde kaybolmasın.
    var markColor: Color {
        switch self {
        case .kandil: return Sky.nightMark
        case .ramazan: return Sky.dawn
        default: return color
        }
    }
}
