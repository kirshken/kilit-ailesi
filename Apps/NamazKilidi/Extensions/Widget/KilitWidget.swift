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
        let found = spans(state.calculation, location: location, now: now, limit: limit)
        // Kutup bölgesi gibi vaktin hesaplanamadığı yerde boş kalmasın.
        let spans = found.isEmpty ? self.spans(state.calculation, location: .fallback, now: now, limit: limit) : found
        let name = found.isEmpty ? PrayerLocation.fallback.name : location.name
        return spans.map { PrayerEntry(date: max(now, $0.start), span: $0, place: name) }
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
        .contentMarginsDisabled()
    }
}

struct NextPrayerView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    private var span: PrayerSpan { entry.span }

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
            HStack(spacing: 0) {
                block
                VStack(spacing: 0) {
                    ForEach(NotifySlot.allCases, id: \.self) { slot in
                        HStack(spacing: 4) {
                            Text(slot.title)
                            Spacer(minLength: 0)
                            Text(clock(slot.date(in: span.day)))
                        }
                        .font(.skyFixed(13, slot == span.next ? .black : .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 14)
                        .band(slot)
                    }
                }
            }
            .widgetBackground(span.current.color)
        default:
            block.widgetBackground(span.current.color)
        }
    }

    private var block: some View {
        SkyBlock(top: entry.place, label: L("\(span.next.title) vaktine"), bottom: clock(span.end)) { countdown }
            .band(span.current)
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

extension PrayerSpan {
    /// İçinde bulunulan vakit; widget onun rengini alır.
    var current: NotifySlot {
        let all = NotifySlot.allCases
        let i = all.firstIndex(of: next) ?? 0
        return all[(i + all.count - 1) % all.count]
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
    /// iOS 17 zemini ayrı ister. Kenar boşluğunu her görünüm kendi verir.
    @ViewBuilder func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(color, for: .widget)
        } else {
            background(color)
        }
    }

    /// Alanı dolduran renkli şerit.
    func band(_ color: Color, on text: Color = .white) -> some View { modifier(Band(color: color, text: text)) }
    func band(_ slot: NotifySlot) -> some View { band(slot.color, on: slot.onColor) }
}

/// Ana ekran tek renge boyandığında (iOS 18) dolu zemin yazıyı örterdi; o zaman zemin çizilmez.
private struct Band: ViewModifier {
    @Environment(\.widgetRenderingMode) private var mode
    let color: Color
    let text: Color

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(mode == .fullColor ? text : .white)
            .background(mode == .fullColor ? color : .clear)
    }
}

/// Tek renkli widget'ların düzeni: üstte yer ya da durum, ortada büyük sayı, altında neyin sayıldığı.
struct SkyBlock<Big: View>: View {
    let top: String
    let label: String
    let bottom: String?
    @ViewBuilder let big: Big

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(top).font(.skyFixed(13, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            big.font(.skyFixed(42, .heavy)).lineLimit(1).minimumScaleFactor(0.4)
            Text(label).font(.skyFixed(15, .bold)).lineLimit(2).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let bottom {
                Text(bottom).font(.skyFixed(13, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
