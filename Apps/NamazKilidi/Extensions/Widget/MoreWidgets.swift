import WidgetKit
import SwiftUI
import KilitCore
import KilitDesign

// MARK: Ortak

/// Widget'ların ortak verisi: ayarlar, konum ve önümüzdeki günlerin vakitleri cihazda hesaplanır.
struct WidgetContext {
    let state = AppConfig.makeState()
    let calendar = AppConfig.calendar
    let now: Date
    let today: DayKey
    let place: String
    let theme: KilitTheme
    /// Dünden başlayarak 5 günün vakitleri.
    let days: [DailyPrayerTimes]

    init(now: Date = Date()) {
        self.now = now
        today = DayKey(now, calendar: calendar)
        theme = KilitTheme(state.theme)
        let start = today.adding(days: -1, calendar: calendar) ?? today
        let found = state.calculation.calculator(for: state.location).times(from: start, days: 5, at: state.location, calendar: calendar)
        if found.isEmpty {
            // Kutup bölgesi gibi vaktin hesaplanamadığı yerde boş kalmasın.
            days = state.calculation.calculator(for: .fallback).times(from: start, days: 5, at: .fallback, calendar: calendar)
            place = PrayerLocation.fallback.name
        } else {
            days = found
            place = state.location.name
        }
    }

    func times(on day: DayKey) -> DailyPrayerTimes? { days.first { $0.day == day } }

    /// Gece yarısı: günlük widget'ların yenilenme anı.
    var nextMidnight: Date {
        (today.adding(days: 1, calendar: calendar)?.startDate(calendar: calendar)) ?? now.addingTimeInterval(3600)
    }
}

func widgetClock(_ date: Date) -> String {
    let c = AppConfig.calendar.dateComponents([.hour, .minute], from: date)
    return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
}

func widgetDate(_ date: Date, format: String = "d MMMM EEEE") -> String {
    let f = DateFormatter()
    f.locale = AppLanguage.locale
    f.calendar = AppConfig.calendar
    f.setPattern(format)
    return f.string(from: date)
}

private struct Countdown: View {
    let from: Date
    let to: Date
    var body: some View {
        Text(timerInterval: from...max(from, to), countsDown: true)
            .environment(\.locale, AppLanguage.timerLocale)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

// MARK: Günün vakitleri

struct TodayTimesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GununVakitleri", provider: PrayerProvider()) { entry in
            TodayTimesView(entry: entry)
        }
        .configurationDisplayName(L("Günün vakitleri"))
        .description(L("Bugünün altı vakti; sıradaki vakit ve kalan süre öne çıkar."))
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct TodayTimesView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    private var span: PrayerSpan { entry.span }
    private var theme: KilitTheme { entry.theme }
    private var large: Bool { family == .systemLarge }

    var body: some View {
        VStack(alignment: .leading, spacing: large ? 10 : 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.place).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(dateLine).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(L("\(span.next.title) vaktine")).font(.caption2).foregroundStyle(theme.accent)
                    Countdown(from: entry.date, to: span.end)
                        .font(.system(size: large ? 22 : 17, weight: .medium, design: .rounded))
                        .multilineTextAlignment(.trailing)
                }
            }
            if large { Divider() }
            if large {
                VStack(spacing: 8) { ForEach(NotifySlot.allCases, id: \.self) { row($0) } }
            } else {
                // Orta boyda üçerli iki sütun.
                HStack(spacing: Spacing.m) {
                    VStack(spacing: 4) { ForEach(NotifySlot.allCases.prefix(3), id: \.self) { row($0) } }
                    VStack(spacing: 4) { ForEach(NotifySlot.allCases.suffix(3), id: \.self) { row($0) } }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetBackground(theme.card)
    }

    private var dateLine: String {
        let hijri = HijriDate(span.day.day).map { " · \($0.text)" } ?? ""
        return widgetDate(span.day.ogle, format: large ? "d MMMM EEEE" : "d MMMM") + hijri
    }

    private func row(_ slot: NotifySlot) -> some View {
        let isNext = slot == span.next
        return HStack(spacing: 6) {
            Image(systemName: slot.widgetSymbol)
                .foregroundStyle(isNext ? theme.accent : theme.sun)
                .frame(width: 16)
            Text(slot.title)
            Spacer(minLength: 4)
            Text(widgetClock(slot.date(in: span.day))).monospacedDigit()
        }
        .font(.system(size: large ? 16 : 13, weight: isNext ? .bold : .regular))
        .foregroundStyle(isNext ? theme.accent : Color.primary.opacity(0.8))
        .padding(.vertical, large ? 4 : 0)
        .padding(.horizontal, large ? 8 : 0)
        .background(isNext && large ? theme.accent.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: Kilit durumu

struct LockStatusEntry: TimelineEntry {
    let date: Date
    /// `nil`: kilit bu sürümde yok.
    let status: LockStatus?
    let theme: KilitTheme
}

struct LockStatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> LockStatusEntry {
        LockStatusEntry(date: Date(), status: .next(.ogle, at: Date().addingTimeInterval(3600)), theme: .namaz)
    }
    func getSnapshot(in context: Context, completion: @escaping (LockStatusEntry) -> Void) {
        completion(entries().first ?? placeholder(in: context))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LockStatusEntry>) -> Void) {
        let list = entries()
        let ctx = WidgetContext()
        // Son durumdan sonra ya da en geç gece yarısı yeniden hesaplanır.
        let refresh = list.count > 1 ? (list.last?.date ?? ctx.nextMidnight) : ctx.nextMidnight
        completion(Timeline(entries: list, policy: .after(refresh)))
    }

    private func entries() -> [LockStatusEntry] {
        let ctx = WidgetContext()
        guard ctx.state.lockFeatureAvailable else {
            return [LockStatusEntry(date: ctx.now, status: nil, theme: ctx.theme)]
        }
        let settings = ctx.state.settings
        let windows = ctx.state.plannedWindows(times: ctx.days, now: ctx.now, limit: 12)
        return LockStatusTimeline.entries(windows: windows, settings: settings, now: ctx.now)
            .map { LockStatusEntry(date: $0.date, status: $0.status, theme: ctx.theme) }
    }
}

struct LockStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KilitDurumu", provider: LockStatusProvider()) { entry in
            LockStatusView(entry: entry)
        }
        .configurationDisplayName(L("Kilit durumu"))
        .description(L("Kilit şu an açık mı, sıradaki kilide ne kadar var."))
        .supportedFamilies([.systemSmall, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct LockStatusView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LockStatusEntry

    private var theme: KilitTheme { entry.theme }

    private var symbol: String {
        switch entry.status {
        case .locked: return "lock.fill"
        case .next: return "lock.open"
        case .paused: return "pause.circle"
        case .off, nil: return "lock.slash"
        }
    }

    private var title: String {
        switch entry.status {
        case .locked(let p, _): return L("\(p.displayName) kilidi açık")
        case .next(let p, _): return L("Sıradaki: \(p.displayName)")
        case .paused: return L("Kilitler duraklatıldı")
        case .off: return L("Kilit kapalı")
        case nil: return L("Kilit bu sürümde yok")
        }
    }

    private var detail: String? {
        switch entry.status {
        case .locked(_, let until): return L("\(widgetClock(until))'e kadar")
        case .next(_, let at): return L("\(widgetClock(at))'te başlar")
        case .paused(let until): return L("\(widgetDate(until, format: "d MMM HH:mm"))'e kadar")
        case .off: return L("Ayarlardan vakit seçin")
        case nil: return nil
        }
    }

    private var target: Date? {
        switch entry.status {
        case .locked(_, let until): return until
        case .next(_, let at): return at
        default: return nil
        }
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            if let target {
                Label { Text(title) + Text(" · ") + Text(target, style: .timer) } icon: { Image(systemName: symbol) }
                    .environment(\.locale, AppLanguage.timerLocale)
            } else {
                Label(title, systemImage: symbol)
            }
        case .accessoryCircular:
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                if let target {
                    Text(widgetClock(target)).font(.system(size: 12, weight: .medium)).monospacedDigit()
                }
            }
            .widgetAccentable()
            .widgetBackground(Color.clear)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(title, systemImage: symbol).font(.headline).lineLimit(1).widgetAccentable()
                if let target { Countdown(from: entry.date, to: target).font(.title3.weight(.medium)) }
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetBackground(Color.clear)
        default:
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(entry.status.isLocked ? theme.accent : theme.sun)
                Spacer(minLength: 0)
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                if let target {
                    Countdown(from: entry.date, to: target).font(.system(size: 28, weight: .light, design: .rounded))
                }
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetBackground(theme.card)
        }
    }
}

private extension Optional where Wrapped == LockStatus {
    var isLocked: Bool {
        if case .locked = self { return true }
        return false
    }
}

// MARK: Ramazan: iftar ve sahur

struct RamadanEntry: TimelineEntry {
    let date: Date
    let countdown: RamadanCountdown
    let theme: KilitTheme
}

struct RamadanProvider: TimelineProvider {
    func placeholder(in context: Context) -> RamadanEntry {
        RamadanEntry(date: Date(), countdown: .iftar(at: Date().addingTimeInterval(7200), day: 12), theme: .namaz)
    }
    func getSnapshot(in context: Context, completion: @escaping (RamadanEntry) -> Void) {
        completion(entries().first ?? placeholder(in: context))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<RamadanEntry>) -> Void) {
        let ctx = WidgetContext()
        completion(Timeline(entries: entries(), policy: .after(ctx.nextMidnight)))
    }

    private func entries() -> [RamadanEntry] {
        let ctx = WidgetContext()
        let tomorrow = ctx.today.adding(days: 1, calendar: ctx.calendar) ?? ctx.today
        // Durum imsak ve iftar anlarında değişir.
        let moments = [ctx.times(on: ctx.today), ctx.times(on: tomorrow)]
            .compactMap { $0 }
            .flatMap { [$0.imsak, $0.aksam] }
            .filter { $0 > ctx.now && $0 < ctx.nextMidnight }
        return ([ctx.now] + moments).sorted().map { date in
            let day = DayKey(date, calendar: ctx.calendar)
            let ramadan = RamadanCalendar.days(around: day, calendar: ctx.calendar)
            return RamadanEntry(date: date,
                                countdown: RamadanCountdown.at(date, today: day, ramadanDays: ramadan, times: ctx.days, calendar: ctx.calendar),
                                theme: ctx.theme)
        }
    }
}

struct RamadanWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RamazanSayaci", provider: RamadanProvider()) { entry in
            RamadanCountdownView(entry: entry)
        }
        .configurationDisplayName(L("İftar ve sahur"))
        .description(L("Ramazan'da iftara ve sahurun bitmesine kalan süre; öncesinde Ramazan'a kalan gün."))
        .supportedFamilies([.systemSmall, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct RamadanCountdownView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RamadanEntry

    private var theme: KilitTheme { entry.theme }

    private var title: String {
        switch entry.countdown {
        case .before: return L("Ramazan'a")
        case .iftar: return L("İftara")
        case .sahur: return L("Sahurun bitmesine")
        case .eid: return L("Bayramınız mübarek")
        }
    }

    private var target: Date? {
        switch entry.countdown {
        case .iftar(let at, _), .sahur(let at, _): return at
        default: return nil
        }
    }

    private var subtitle: String {
        switch entry.countdown {
        case .before(_, let first): return L("1 Ramazan: \(first.startDate(calendar: AppConfig.calendar).map { widgetDate($0, format: "d MMMM") } ?? "")")
        case .iftar(let at, let day): return L("\(day). gün · iftar \(widgetClock(at))")
        case .sahur(let at, let day): return L("\(day). gün · imsak \(widgetClock(at))")
        case .eid: return L("Ramazan bitti")
        }
    }

    private var symbol: String {
        switch entry.countdown {
        case .iftar: return "sunset.fill"
        case .sahur: return "moon.stars.fill"
        default: return "moon.fill"
        }
    }

    private var big: some View {
        Group {
            if let target {
                Countdown(from: entry.date, to: target)
            } else if case .before(let days, _) = entry.countdown {
                Text(L("\(days) gün"))
            } else {
                Text("🌙")
            }
        }
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            if let target {
                Label { Text("\(title) ") + Text(target, style: .timer) } icon: { Image(systemName: symbol) }
                    .environment(\.locale, AppLanguage.timerLocale)
            } else if case .before(let days, _) = entry.countdown {
                Label(L("Ramazan'a \(days) gün"), systemImage: symbol)
            } else {
                Label(title, systemImage: symbol)
            }
        case .accessoryCircular:
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                if let target {
                    Text(widgetClock(target)).font(.system(size: 13, weight: .medium)).monospacedDigit()
                } else if case .before(let days, _) = entry.countdown {
                    Text(L("\(days)g")).font(.system(size: 13, weight: .medium)).monospacedDigit()
                }
            }
            .widgetAccentable()
            .widgetBackground(Color.clear)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(title, systemImage: symbol).font(.headline).lineLimit(1).widgetAccentable()
                big.font(.title3.weight(.medium))
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetBackground(Color.clear)
        default:
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(theme.sun)
                Spacer(minLength: 0)
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.accent)
                big.font(.system(size: 30, weight: .light, design: .rounded))
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetBackground(theme.card)
        }
    }
}

// MARK: Oruç takvimi

struct FastingEntry: TimelineEntry {
    let date: Date
    /// Ramazan'ın kaçıncı günü (içindeyse).
    let day: Int?
    let total: Int
    let kept: Int
    let missed: Int
    let daysUntil: Int?
    let kazaOruc: Int
    let theme: KilitTheme
}

struct FastingProvider: TimelineProvider {
    func placeholder(in context: Context) -> FastingEntry {
        FastingEntry(date: Date(), day: 12, total: 30, kept: 11, missed: 1, daysUntil: nil, kazaOruc: 3, theme: .namaz)
    }
    func getSnapshot(in context: Context, completion: @escaping (FastingEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<FastingEntry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .after(WidgetContext().nextMidnight)))
    }

    private func entry() -> FastingEntry {
        let ctx = WidgetContext()
        let days = RamadanCalendar.days(around: ctx.today, calendar: ctx.calendar)
        let log = ctx.state.ramadan
        let index = days.firstIndex(of: ctx.today)
        var until: Int?
        if index == nil, let first = days.first,
           let a = ctx.today.startDate(calendar: ctx.calendar), let b = first.startDate(calendar: ctx.calendar) {
            until = ctx.calendar.dateComponents([.day], from: a, to: b).day
        }
        return FastingEntry(date: ctx.now, day: index.map { $0 + 1 }, total: max(days.count, 29),
                            kept: days.filter { log.fasts[$0] == .kept }.count,
                            missed: days.filter { log.fasts[$0] == .missed || log.fasts[$0] == .excused }.count,
                            daysUntil: until, kazaOruc: ctx.state.kaza[.oruc], theme: ctx.theme)
    }
}

struct FastingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OrucTakvimi", provider: FastingProvider()) { entry in
            FastingView(entry: entry)
        }
        .configurationDisplayName(L("Oruç takvimi"))
        .description(L("Ramazan'da tuttuğunuz oruçlar ve kaza orucu sayınız."))
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct FastingView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FastingEntry

    private var theme: KilitTheme { entry.theme }
    private var progress: Double { Double(entry.kept) / Double(max(1, entry.total)) }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: progress) {
                Image(systemName: "moon.fill")
            } currentValueLabel: {
                Text(entry.day == nil ? "\(entry.kazaOruc)" : "\(entry.kept)").monospacedDigit()
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
            .widgetBackground(Color.clear)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(entry.day.map { L("Ramazan \($0). gün") } ?? L("Oruç takvimi"), systemImage: "moon.fill")
                    .font(.headline).lineLimit(1).widgetAccentable()
                if entry.day != nil {
                    Text(L("\(entry.kept)/\(entry.total) oruç tutuldu")).font(.callout)
                } else if let until = entry.daysUntil {
                    Text(L("Ramazan'a \(until) gün")).font(.callout)
                }
                Text(L("Kaza orucu: \(entry.kazaOruc)")).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetBackground(Color.clear)
        default:
            VStack(alignment: .leading, spacing: 5) {
                Label(entry.day.map { L("\($0). gün") } ?? L("Oruç"), systemImage: "moon.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.sun)
                Spacer(minLength: 0)
                if entry.day != nil || entry.kept > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(entry.kept)").font(.system(size: 34, weight: .light, design: .rounded))
                        Text("/\(entry.total)").font(.callout).foregroundStyle(.secondary)
                    }
                    ProgressView(value: progress).tint(theme.accent)
                } else if let until = entry.daysUntil {
                    Text(L("Ramazan'a")).font(.caption).foregroundStyle(theme.accent)
                    Text(L("\(until) gün")).font(.system(size: 30, weight: .light, design: .rounded))
                }
                Text(L("Kaza orucu: \(entry.kazaOruc)")).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetBackground(theme.card)
        }
    }
}

// MARK: Kaza takibi

struct KazaEntry: TimelineEntry {
    let date: Date
    let kaza: KazaLog
    let theme: KilitTheme
    var namazTotal: Int { KazaLog.Kind.namaz.reduce(0) { $0 + kaza[$1] } }
}

struct KazaProvider: TimelineProvider {
    func placeholder(in context: Context) -> KazaEntry {
        KazaEntry(date: Date(), kaza: KazaLog(counts: [.sabah: 40, .ogle: 35, .ikindi: 30, .aksam: 20, .yatsi: 25, .vitir: 10, .oruc: 3]), theme: .namaz)
    }
    func getSnapshot(in context: Context, completion: @escaping (KazaEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<KazaEntry>) -> Void) {
        // Uygulama kaza sayısı değişince widget'ı yeniler.
        completion(Timeline(entries: [entry()], policy: .never))
    }
    private func entry() -> KazaEntry {
        let ctx = WidgetContext()
        return KazaEntry(date: ctx.now, kaza: ctx.state.kaza, theme: ctx.theme)
    }
}

struct KazaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KazaTakibi", provider: KazaProvider()) { entry in
            KazaView(entry: entry)
        }
        .configurationDisplayName(L("Kaza takibi"))
        .description(L("Kılınacak kaza namazı ve kaza orucu sayınız."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryRectangular])
    }
}

struct KazaView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KazaEntry

    private var theme: KilitTheme { entry.theme }

    var body: some View {
        switch family {
        case .accessoryInline:
            Label(L("Kaza: \(entry.namazTotal) namaz · \(entry.kaza[.oruc]) oruç"), systemImage: "checklist")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(L("Kaza"), systemImage: "checklist").font(.headline).widgetAccentable()
                Text(L("\(entry.namazTotal) namaz")).font(.title3.weight(.medium))
                Text(L("\(entry.kaza[.oruc]) oruç")).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetBackground(Color.clear)
        case .systemMedium:
            HStack(spacing: Spacing.m) {
                total
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(KazaLog.Kind.allCases, id: \.self) { kind in
                        HStack {
                            Text(kind.title).foregroundStyle(.secondary)
                            Spacer(minLength: 2)
                            Text("\(entry.kaza[kind])").monospacedDigit().fontWeight(.semibold)
                        }
                        .font(.system(size: 13))
                    }
                }
            }
            .widgetBackground(theme.card)
        default:
            total.widgetBackground(theme.card)
        }
    }

    private var total: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(L("Kaza"), systemImage: "checklist").font(.caption.weight(.semibold)).foregroundStyle(theme.sun)
            Spacer(minLength: 0)
            Text("\(entry.namazTotal)").font(.system(size: 36, weight: .light, design: .rounded)).monospacedDigit()
            Text(L("namaz")).font(.caption).foregroundStyle(theme.accent)
            Text(L("\(entry.kaza[.oruc]) oruç")).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: Günün ayeti

struct VerseEntry: TimelineEntry {
    let date: Date
    let verse: WidgetVerse?
    let theme: KilitTheme
}

struct VerseProvider: TimelineProvider {
    func placeholder(in context: Context) -> VerseEntry {
        VerseEntry(date: Date(),
                   verse: WidgetVerse(day: DayKey(Date(), calendar: AppConfig.calendar), surah: 94, number: 6,
                                      arabic: "إِنَّ مَعَ الْعُسْرِ يُسْرًا", meal: L("Elbette güçlükle beraber bir kolaylık vardır.")),
                   theme: .namaz)
    }
    func getSnapshot(in context: Context, completion: @escaping (VerseEntry) -> Void) {
        let e = entries()
        completion(e.first?.verse == nil ? placeholder(in: context) : e[0])
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<VerseEntry>) -> Void) {
        let e = entries()
        completion(Timeline(entries: e, policy: .after(e.last.map { $0.date.addingTimeInterval(86_400) } ?? WidgetContext().nextMidnight)))
    }

    /// Uygulamanın yazdığı günlük ayetlerden bugün ve sonrası; her biri kendi gününün başında.
    private func entries() -> [VerseEntry] {
        let ctx = WidgetContext()
        let verses = ctx.state.widgetVerses.filter { $0.day >= ctx.today }.sorted { $0.day < $1.day }
        guard !verses.isEmpty else { return [VerseEntry(date: ctx.now, verse: nil, theme: ctx.theme)] }
        return verses.map { v in
            let start = v.day == ctx.today ? ctx.now : (v.day.startDate(calendar: ctx.calendar) ?? ctx.now)
            return VerseEntry(date: start, verse: v, theme: ctx.theme)
        }
    }
}

struct VerseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GununAyeti", provider: VerseProvider()) { entry in
            VerseView(entry: entry)
        }
        .configurationDisplayName(L("Günün ayeti"))
        .description(L("Her gün bir ayet; indirdiğiniz meal varsa anlamıyla birlikte."))
        .supportedFamilies([.systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct VerseView: View {
    @Environment(\.widgetFamily) private var family
    let entry: VerseEntry

    private var theme: KilitTheme { entry.theme }

    var body: some View {
        if let v = entry.verse {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(Surahs.names[v.surah - 1]) \(v.number)").font(.caption.weight(.semibold)).widgetAccentable()
                    Text(v.meal ?? v.arabic)
                        .font(.caption)
                        .lineLimit(3)
                        .multilineTextAlignment(v.meal == nil ? .trailing : .leading)
                }
                .frame(maxWidth: .infinity, alignment: v.meal == nil ? .trailing : .leading)
                .widgetBackground(Color.clear)
            default:
                VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 6) {
                    Label(L("Günün ayeti"), systemImage: "book.closed.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(theme.sun)
                    Text(v.arabic)
                        .font(.system(size: family == .systemLarge ? 24 : 17))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .environment(\.layoutDirection, .rightToLeft)
                        .lineLimit(family == .systemLarge ? 6 : 2)
                        .minimumScaleFactor(0.7)
                    if let meal = v.meal {
                        Text(meal)
                            .font(.system(size: family == .systemLarge ? 15 : 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(family == .systemLarge ? 8 : 3)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                    Text("\(Surahs.names[v.surah - 1]) \(v.number)").font(.caption2).foregroundStyle(theme.accent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .widgetBackground(theme.card)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Label(L("Günün ayeti"), systemImage: "book.closed.fill").font(.caption.weight(.semibold)).foregroundStyle(theme.sun)
                Text(L("Uygulamada Kur'an sekmesini bir kez açın; ayet burada görünür."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .widgetBackground(family == .accessoryRectangular ? Color.clear : theme.card)
        }
    }
}
