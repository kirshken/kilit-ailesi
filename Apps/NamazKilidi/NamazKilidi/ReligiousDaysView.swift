import SwiftUI
import KilitCore
import KilitDesign

/// Önümüzdeki bir yılın dini gün ve geceleri, kalan gün sayısıyla.
struct ReligiousDaysView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme

    var body: some View {
        let days = model.religiousDays()
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Dini Günler ve Geceler")).font(.title2.bold())
                    Text(L("Bugün \(model.hijriToday)")).font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.top, Spacing.s)

                VStack(spacing: 0) {
                    ForEach(days) { item in
                        row(item)
                        if item.id != days.last?.id {
                            Divider().padding(.leading, 56)
                        }
                    }
                }
                .padding(.vertical, Spacing.xs)
                .background(theme.card, in: RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous).stroke(theme.track.opacity(0.6), lineWidth: 0.5))

                Text(L("Tarihler Diyanet'in kullandığı hicri takvime göre hesaplanır. Kandiller, o günün akşamından itibaren idrak edilir."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.bottom, Spacing.l)
        }
        .background(theme.background.ignoresSafeArea())
    }

    private func row(_ item: ReligiousDay) -> some View {
        let remaining = daysUntil(item.day)
        return HStack(spacing: Spacing.m) {
            Image(systemName: symbol(item.kind))
                .font(.title3)
                .foregroundStyle(color(item.kind))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.body.weight(.semibold))
                Text("\(TurkishDate.short(item.day, calendar: model.calendar)) · \(item.hijri.text)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(remaining == 0 ? L("Bugün") : (remaining == 1 ? L("Yarın") : L("\(remaining) gün")))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(remaining <= 1 ? theme.accent : .secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s + 4)
        .accessibilityElement(children: .combine)
    }

    private func daysUntil(_ day: DayKey) -> Int {
        guard let a = model.today.startDate(calendar: model.calendar),
              let b = day.startDate(calendar: model.calendar) else { return 0 }
        return model.calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    private func symbol(_ kind: ReligiousDay.Kind) -> String {
        switch kind {
        case .kandil: return "sparkles"
        case .ramazan: return "moon.stars.fill"
        case .bayram: return "gift.fill"
        case .arefe: return "sunset.fill"
        case .takvim: return "calendar"
        }
    }

    private func color(_ kind: ReligiousDay.Kind) -> Color {
        switch kind {
        case .kandil: return theme.sun
        case .ramazan: return .purple
        case .bayram: return .orange
        case .arefe, .takvim: return theme.accent
        }
    }
}
