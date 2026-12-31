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
    /// Dünden başlayarak 5 günün vakitleri.
    let days: [DailyPrayerTimes]

    init(now: Date = Date()) {
        self.now = now
        today = DayKey(now, calendar: calendar)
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
        .contentMarginsDisabled()
    }
}

struct TodayTimesView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    private var span: PrayerSpan { entry.span }

    var body: some View {
        if family == .systemLarge { large } else { medium }
    }

    // MARK: Büyük boy: uygulamadaki gibi şeritler; içinde bulunulan vakit açık

    private var large: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.place).font(.skyFixed(17, .heavy))
                Spacer(minLength: 8)
                Text(dateLine).font(.skyFixed(13)).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 18)
            .padding(.top, 15)
            .padding(.bottom, 11)
            ForEach(NotifySlot.allCases, id: \.self) { slot in
                let open = slot == span.current
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(slot.title)
                        Spacer(minLength: 8)
                        Text(widgetClock(slot.date(in: span.day)))
                    }
                    .font(.skyFixed(16, .bold))
                    .frame(height: 38)
                    if open {
                        Countdown(from: entry.date, to: span.end).font(.skyFixed(46, .heavy))
                        Text(L("\(span.next.title) vaktine")).font(.skyFixed(15, .bold))
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 18)
                .band(slot)
                .frame(height: open ? nil : 38)
            }
        }
        .widgetBackground(Sky.paper)
    }

    // MARK: Orta boy: altı vakit yan yana

    private var medium: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.place).font(.skyFixed(16, .heavy))
                    Text(dateLine).font(.skyFixed(12)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Countdown(from: entry.date, to: span.end)
                        .font(.skyFixed(24, .heavy))
                        .multilineTextAlignment(.trailing)
                    Text(L("\(span.next.title) vaktine")).font(.skyFixed(12, .semibold))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 16)
            .frame(height: 68)
            HStack(spacing: 0) {
                ForEach(NotifySlot.allCases, id: \.self) { slot in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(slot.title).font(.skyFixed(12, slot == span.next ? .black : .semibold))
                        // Sıradaki vakit çizgiyle işaretli.
                        if slot == span.next { Rectangle().frame(width: 20, height: 3) }
                        Spacer(minLength: 0)
                        Text(widgetClock(slot.date(in: span.day))).font(.skyFixed(15, .heavy))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 7)
                    .padding(.top, 10)
                    .padding(.bottom, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .band(slot)
                }
            }
        }
        .widgetBackground(Sky.paper)
    }

    private var dateLine: String {
        let hijri = HijriDate(span.day.day).map { ", \($0.text)" } ?? ""
        return widgetDate(span.day.ogle, format: "d MMMM") + hijri
    }
}

// MARK: Kilit durumu

struct LockStatusEntry: TimelineEntry {
    let date: Date
    /// `nil`: kilit bu sürümde yok.
    let status: LockStatus?
}

struct LockStatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> LockStatusEntry {
        LockStatusEntry(date: Date(), status: .next(.ogle, at: Date().addingTimeInterval(3600)))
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
            return [LockStatusEntry(date: ctx.now, status: nil)]
        }
        let settings = ctx.state.settings
        let windows = ctx.state.plannedWindows(times: ctx.days, now: ctx.now, limit: 12)
        return LockStatusTimeline.entries(windows: windows, settings: settings, now: ctx.now)
            .map { LockStatusEntry(date: $0.date, status: $0.status) }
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
        .contentMarginsDisabled()
    }
}

struct LockStatusView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LockStatusEntry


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
            Group {
                if let target {
                    SkyBlock(top: L("Kilit"), label: title, bottom: detail) { Countdown(from: entry.date, to: target) }
                } else {
                    SkyBlock(top: L("Kilit"), label: title, bottom: detail) { Image(systemName: symbol) }
                }
            }
            .band(entry.status.isLocked ? Sky.sunset : Sky.night)
            .widgetBackground(entry.status.isLocked ? Sky.sunset : Sky.night)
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
}

struct RamadanProvider: TimelineProvider {
    func placeholder(in context: Context) -> RamadanEntry {
        RamadanEntry(date: Date(), countdown: .iftar(at: Date().addingTimeInterval(7200), day: 12))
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
                                countdown: RamadanCountdown.at(date, today: day, ramadanDays: ramadan, times: ctx.days, calendar: ctx.calendar))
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
        .contentMarginsDisabled()
    }
}

struct RamadanCountdownView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RamadanEntry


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
                Image(systemName: "moon.stars.fill")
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
            SkyBlock(top: L("Ramazan"), label: title, bottom: subtitle) { big }
                .band(entry.countdown.color, on: entry.countdown.onColor)
                .widgetBackground(entry.countdown.color)
        }
    }
}

// MARK: Oruç takvimi

struct FastingEntry: TimelineEntry {
    let date: Date
    /// Ramazan'ın kaçıncı günü (içindeyse).
    let day: Int?
    /// Her günün durumu, Ramazan'ın ilk gününden başlayarak.
    let states: [FastState?]
    let daysUntil: Int?
    let kazaOruc: Int
    var total: Int { states.count }
    var kept: Int { states.filter { $0 == .kept }.count }
}

struct FastingProvider: TimelineProvider {
    func placeholder(in context: Context) -> FastingEntry {
        FastingEntry(date: Date(), day: 12, states: (0..<30).map { $0 == 6 ? .missed : $0 < 11 ? .kept : nil }, daysUntil: nil, kazaOruc: 3)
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
        return FastingEntry(date: ctx.now, day: index.map { $0 + 1 }, states: days.map { log.fasts[$0] },
                            daysUntil: until, kazaOruc: ctx.state.kaza[.oruc])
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
        .contentMarginsDisabled()
    }
}

struct FastingView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FastingEntry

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
            if entry.day == nil, let until = entry.daysUntil {
                SkyBlock(top: L("Oruç takvimi"), label: L("Ramazan'a"), bottom: L("Kaza orucu: \(entry.kazaOruc)")) {
                    Text(L("\(until) gün"))
                }
                .band(Sky.late)
                .widgetBackground(Sky.late)
            } else {
                calendar.widgetBackground(Sky.paper)
            }
        }
    }

    /// Ramazan'ın günleri küçük kareler: dolu tutuldu, kırmızı tutulamadı, çerçeve henüz işaretsiz.
    private var calendar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(entry.day.map { L("Ramazan \($0). gün") } ?? L("Oruç takvimi")).font(.skyFixed(13, .semibold))
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text("\(entry.kept)").font(.skyFixed(42, .heavy))
                Text("/\(entry.total)").font(.skyFixed(17, .bold)).foregroundStyle(.secondary)
            }
            .environment(\.layoutDirection, .leftToRight)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 10), spacing: 3) {
                ForEach(Array(entry.states.enumerated()), id: \.offset) { index, state in
                    square(state, isToday: index + 1 == entry.day).aspectRatio(1, contentMode: .fit)
                }
            }
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text(L("Kaza orucu: \(entry.kazaOruc)")).font(.skyFixed(13, .semibold)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder private func square(_ state: FastState?, isToday: Bool) -> some View {
        switch state {
        case .kept?: Rectangle().fill(Sky.amber)
        case .missed?: Rectangle().fill(Sky.sunset)
        case .excused?: Rectangle().fill(Sky.sunset.opacity(0.45))
        case nil: Rectangle().strokeBorder(isToday ? Color.primary : Sky.line, lineWidth: isToday ? 2 : 1)
        }
    }
}

// MARK: Kaza takibi

struct KazaEntry: TimelineEntry {
    let date: Date
    let kaza: KazaLog
    var namazTotal: Int { KazaLog.Kind.namaz.reduce(0) { $0 + kaza[$1] } }
}

struct KazaProvider: TimelineProvider {
    func placeholder(in context: Context) -> KazaEntry {
        KazaEntry(date: Date(), kaza: KazaLog(counts: [.sabah: 40, .ogle: 35, .ikindi: 30, .aksam: 20, .yatsi: 25, .vitir: 10, .oruc: 3]))
    }
    func getSnapshot(in context: Context, completion: @escaping (KazaEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<KazaEntry>) -> Void) {
        // Uygulama kaza sayısı değişince widget'ı yeniler.
        completion(Timeline(entries: [entry()], policy: .never))
    }
    private func entry() -> KazaEntry {
        let ctx = WidgetContext()
        return KazaEntry(date: ctx.now, kaza: ctx.state.kaza)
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
        .contentMarginsDisabled()
    }
}

struct KazaView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KazaEntry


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
            HStack(spacing: 0) {
                total.frame(width: 130)
                VStack(spacing: 0) {
                    ForEach(KazaLog.Kind.allCases, id: \.self) { kind in
                        HStack {
                            Text(kind.title)
                            Spacer(minLength: 2)
                            Text("\(entry.kaza[kind])").font(.skyFixed(12, .heavy))
                        }
                        .font(.skyFixed(12, .semibold))
                        .lineLimit(1)
                        .frame(maxHeight: .infinity)
                        .overlay(alignment: .bottom) {
                            if kind != KazaLog.Kind.allCases.last { Rectangle().fill(Sky.line).frame(height: 1) }
                        }
                    }
                }
                .padding(.vertical, 8)
                .padding(.trailing, 16)
            }
            .widgetBackground(Sky.paper)
        default:
            total.widgetBackground(Sky.paper)
        }
    }

    private var total: some View {
        SkyBlock(top: L("Kaza"), label: L("namaz"), bottom: L("\(entry.kaza[.oruc]) oruç")) {
            Text("\(entry.namazTotal)")
        }
    }
}

// MARK: Günün ayeti

struct VerseEntry: TimelineEntry {
    let date: Date
    let verse: WidgetVerse?
}

struct VerseProvider: TimelineProvider {
    func placeholder(in context: Context) -> VerseEntry {
        VerseEntry(date: Date(),
                   verse: WidgetVerse(day: DayKey(Date(), calendar: AppConfig.calendar), surah: 94, number: 6,
                                      arabic: "إِنَّ مَعَ الْعُسْرِ يُسْرًا", meal: L("Elbette güçlükle beraber bir kolaylık vardır.")))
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
        guard !verses.isEmpty else { return [VerseEntry(date: ctx.now, verse: nil)] }
        return verses.map { v in
            let start = v.day == ctx.today ? ctx.now : (v.day.startDate(calendar: ctx.calendar) ?? ctx.now)
            return VerseEntry(date: start, verse: v)
        }
    }
}

struct VerseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GununAyeti", provider: VerseProvider()) { entry in
            VerseView(entry: entry)
        }
        .configurationDisplayName(L("Günün ayeti"))
        .description(L("Her gün bir ayet, anlamıyla birlikte."))
        .supportedFamilies([.systemMedium, .systemLarge, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct VerseView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    let entry: VerseEntry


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
                // Ayet yarım kesilmesin: ikisi birden sığmazsa yalnızca anlamı gösterilir.
                ViewThatFits(in: .vertical) {
                    both(v, arabic: large ? 30 : 21, meal: large ? 17 : 14)
                    both(v, arabic: large ? 24 : 17, meal: large ? 15 : 12)
                    if large { both(v, arabic: 20, meal: 13) }
                    single(v, size: large ? 20 : 15)
                    single(v, size: large ? 16 : 12).minimumScaleFactor(0.6)
                }
                .widgetBackground(Sky.night)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Günün ayeti")).font(.skyFixed(15, .heavy))
                Text(L("Uygulamada Kur'an sekmesini bir kez açın; ayet burada görünür."))
                    .font(.skyFixed(13))
            }
            .padding(family == .accessoryRectangular ? 0 : 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(family == .accessoryRectangular ? Color.primary : .white)
            .widgetBackground(family == .accessoryRectangular ? Color.clear : Sky.night)
        }
    }

    private var large: Bool { family == .systemLarge }

    /// Okuma ekranındaki gibi: Arapça düz zeminde, anlamı gece renginin üstünde.
    @ViewBuilder private func both(_ v: WidgetVerse, arabic: CGFloat, meal: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(v.arabic)
                .font(.mushafFixed(arabic))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.layoutDirection, .rightToLeft)
                .background(paper)
            VStack(alignment: .leading, spacing: 4) {
                if let text = v.meal {
                    Text(text).font(.skyFixed(meal)).fixedSize(horizontal: false, vertical: true)
                }
                source(v)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
        }
    }

    private func single(_ v: WidgetVerse, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(v.meal ?? v.arabic).font(v.meal == nil ? .mushafFixed(size) : .skyFixed(size))
            source(v)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(.white)
    }

    private func source(_ v: WidgetVerse) -> some View {
        Text("\(Surahs.names[v.surah - 1]) \(v.number)").font(.skyFixed(12, .bold)).lineLimit(1)
    }

    /// Tek renge boyanan ana ekranda zemin çizilmez.
    private var paper: Color { mode == .fullColor ? Sky.paper : .clear }
}
