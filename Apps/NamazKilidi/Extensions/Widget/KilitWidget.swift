import WidgetKit
import SwiftUI
import KilitCore
import KilitDesign

@main
struct KilitWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextPrayerWidget()
        TodayTimesWidget()
        LockStatusWidget()
        RamadanWidget()
        FastingWidget()
        KazaWidget()
        VerseWidget()
    }
}

struct PrayerEntry: TimelineEntry {
    let date: Date
    let span: PrayerSpan
    let place: String
    let theme: KilitTheme
}

/// Vakitleri cihazda hesaplar; internet ve arka plan işi gerekmez. Sayaç kendiliğinden işler,
/// çizelgede yalnızca vakitlerin değiştiği anlar vardır.
struct PrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry { entries(limit: 1)[0] }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        completion(entries(limit: 1)[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        completion(Timeline(entries: entries(limit: 12), policy: .atEnd))
    }

    private func entries(limit: Int) -> [PrayerEntry] {
        let state = AppConfig.makeState()
        let now = Date()
        let location = state.location
        let theme = KilitTheme(state.theme)
        let found = spans(state.calculation, location: location, now: now, limit: limit)
        // Kutup bölgesi gibi vaktin hesaplanamadığı yerde boş kalmasın.
        let spans = found.isEmpty ? self.spans(state.calculation, location: .fallback, now: now, limit: limit) : found
        let name = found.isEmpty ? PrayerLocation.fallback.name : location.name
        return spans.map { PrayerEntry(date: max(now, $0.start), span: $0, place: name, theme: theme) }
    }

    private func spans(_ calculation: CalculationSettings, location: PrayerLocation, now: Date, limit: Int) -> [PrayerSpan] {
        let calendar = AppConfig.calendar
        let today = DayKey(now, calendar: calendar)
        // Uygulamadaki hesap yöntemi ve dakika ayarları burada da geçerli.
        let days = calculation.calculator(for: location)
            .times(from: today.adding(days: -1, calendar: calendar) ?? today, days: 5, at: location, calendar: calendar)
        return PrayerTimeline.spans(days: days, now: now, limit: limit)
    }
}

struct NextPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SiradakiVakit", provider: PrayerProvider()) { entry in
            NextPrayerView(entry: entry)
        }
        .configurationDisplayName(L("Sıradaki vakit"))
        .description(L("Sıradaki namaz vakti ve kalan süre."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct NextPrayerView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    private var span: PrayerSpan { entry.span }
    private var theme: KilitTheme { entry.theme }

    var body: some View {
        switch family {
        case .accessoryInline:
            Label("\(span.next.title) \(clock(span.end))", systemImage: span.next.widgetSymbol)
        case .accessoryCircular:
            ProgressView(timerInterval: span.start...span.end, countsDown: true) {
                Text(span.next.title)
            } currentValueLabel: {
                VStack(spacing: 0) {
                    Text(span.next.title).font(.system(size: 11, weight: .semibold))
                    Text(clock(span.end)).font(.system(size: 13, weight: .medium)).monospacedDigit()
                }
                .minimumScaleFactor(0.7)
            }
            .progressViewStyle(.circular)
            .widgetBackground(Color.clear)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(span.next.title, systemImage: span.next.widgetSymbol).font(.headline).widgetAccentable()
                countdown.font(.title3.weight(.medium))
                Text("\(clock(span.end)) · \(entry.place)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetBackground(Color.clear)
        case .systemMedium:
            HStack(spacing: Spacing.m) {
                summary
                VStack(spacing: 5) {
                    ForEach(NotifySlot.allCases, id: \.self) { slot in
                        HStack {
                            Text(slot.title)
                            Spacer()
                            Text(clock(slot.date(in: span.day))).monospacedDigit()
                        }
                        .font(.system(size: 13, weight: slot == span.next ? .bold : .regular))
                        .foregroundStyle(slot == span.next ? theme.accent : Color.primary.opacity(0.75))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .widgetBackground(theme.card)
        default:
            summary.widgetBackground(theme.card)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: span.next.widgetSymbol).foregroundStyle(theme.sun)
                Text(entry.place).foregroundStyle(.secondary).lineLimit(1)
            }
            .font(.caption)
            Spacer(minLength: 0)
            Text(L("\(span.next.title) vaktine"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.accent)
            countdown
                .font(.system(size: 32, weight: .light, design: .rounded))
            ProgressView(timerInterval: span.start...span.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(theme.accent)
            Text(clock(span.end)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var countdown: some View {
        Text(timerInterval: entry.date...max(entry.date, span.end), countsDown: true)
            .environment(\.locale, AppLanguage.timerLocale)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private func clock(_ date: Date) -> String {
        let c = AppConfig.calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

extension NotifySlot {
    var widgetSymbol: String {
        switch self {
        case .imsak: return "moon.haze.fill"
        case .gunes: return "sunrise.fill"
        case .ogle: return "sun.max.fill"
        case .ikindi: return "sun.haze.fill"
        case .aksam: return "sunset.fill"
        case .yatsi: return "moon.stars.fill"
        }
    }
}

extension View {
    /// iOS 17 zemini ayrı ister; iOS 16'da kenar boşluğu da elle verilir.
    @ViewBuilder func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(color, for: .widget)
        } else if color == .clear {
            self
        } else {
            padding(Spacing.m).background(color)
        }
    }
}
