import SwiftUI
import KilitCore
import KilitDesign

/// Ramazan ekranı: iftar ve sahur sayacı, sahur uyandırması, imsakiye, oruç ve teravih takibi,
/// tutulamayan günlerin kaza orucuna eklenmesi, Kadir Gecesi hatırlatması.
struct RamadanView: View {
    @EnvironmentObject private var model: AppModel
    @State private var movedMessage: String?

    var body: some View {
        let days = model.ramadanDays
        let times = model.ramadanTimes()
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    banner(days: days, times: times, now: context.date)
                }
                if days.contains(model.today) { todayRow }
                reminders
                if AppConfig.familyFeatureEnabled { family }
                kaza(days: days)
                calendar(times: times)
            }
            .padding(.bottom, Spacing.l)
        }
        .background(Sky.paper.ignoresSafeArea())
        .navigationTitle(L("Ramazan \(days.first.flatMap { HijriDate($0)?.year }.map(String.init) ?? "")"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(barColor(days: days, times: times), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(countdown(days: days, times: times, now: Date()) == .eid ? .light : .dark, for: .navigationBar)
        .statusBarText(countdown(days: days, times: times, now: Date()) == .eid ? .dark : .light)
    }

    private func countdown(days: [DayKey], times: [DailyPrayerTimes], now: Date) -> RamadanCountdown {
        RamadanCountdown.at(now, today: model.today, ramadanDays: days, times: times, calendar: model.calendar)
    }

    private func barColor(days: [DayKey], times: [DailyPrayerTimes]) -> Color {
        countdown(days: days, times: times, now: Date()).color
    }

    // MARK: Sayaç

    private func banner(days: [DayKey], times: [DailyPrayerTimes], now: Date) -> some View {
        let state = countdown(days: days, times: times, now: now)
        return VStack(alignment: .leading, spacing: 2) {
            switch state {
            case .before(let left, let first):
                big(Text(L("\(left) gün")))
                Text(L("Ramazan'a")).font(.sky(20, .semibold, relativeTo: .title3))
                footer { Text(L("1 Ramazan: \(TurkishDate.short(first, calendar: model.calendar))")) }
            case .iftar(let at, let day):
                timer(to: at, now: now)
                Text(L("İftara kalan")).font(.sky(20, .semibold, relativeTo: .title3))
                footer { today(day) }
            case .sahur(let at, let day):
                timer(to: at, now: now)
                Text(L("Sahurun bitmesine kalan")).font(.sky(20, .semibold, relativeTo: .title3))
                footer { today(day) }
            case .eid:
                Text(L("Bayramınız mübarek")).font(.sky(38, .heavy, relativeTo: .largeTitle))
                Text(L("Ramazan bitti")).font(.sky(20, .semibold, relativeTo: .title3))
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(state.onColor)
        .background(alignment: .bottom) {
            // Aşağı çekince üstte zemin rengi görünmesin.
            state.color.padding(.top, -800)
        }
    }

    private func big(_ text: Text) -> some View {
        text
            .font(.custom("Schibsted Grotesk", fixedSize: 88).weight(.heavy))
            .tracking(-1)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .frame(maxWidth: .infinity, maxHeight: 100, alignment: .leading)
    }

    private func timer(to target: Date, now: Date) -> some View {
        big(Text(timerInterval: now...max(now, target), countsDown: true))
            .environment(\.locale, AppLanguage.timerLocale)
    }

    private func footer<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content().font(.sky(16, relativeTo: .callout)).padding(.top, 18)
    }

    /// Sayacın ait olduğu gün: iftardan sonra yarının imsağı ve iftarı.
    private func today(_ day: Int) -> some View {
        let times = model.ramadanTimes()
        return VStack(alignment: .leading, spacing: 2) {
            Text(L("\(day). gün · Hayırlı Ramazanlar"))
            if times.indices.contains(day - 1) {
                let t = times[day - 1]
                HStack(spacing: Spacing.l) {
                    Text(L("İmsak \(TurkishDate.time(t.imsak, calendar: model.calendar))"))
                    Text(L("İftar \(TurkishDate.time(t.aksam, calendar: model.calendar))"))
                }
            }
        }
    }

    // MARK: Bugünün orucu

    private var todayRow: some View {
        let state = model.ramadan.fasts[model.today]
        let teravih = model.ramadan.teravih.contains(model.today)
        return section {
            SectionLabel(L("Bugünkü oruç"))
            HStack(spacing: Spacing.s) {
                choice(L("Tuttum"), on: state == .kept) { set(.kept, state) }
                choice(L("Tutamadım"), on: state == .missed) { set(.missed, state) }
                choice(L("Mazeretliyim"), on: state == .excused) { set(.excused, state) }
            }
            choice(teravih ? L("Teravih kılındı") : L("Teravih kıldım"), on: teravih) { model.ramadan.toggleTeravih(model.today) }
        }
    }

    private func set(_ new: FastState, _ old: FastState?) {
        model.ramadan.setFast(new == old ? nil : new, on: model.today)
    }

    private func choice(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.sky(16, .bold, relativeTo: .callout))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(on ? Sky.ink : Color.primary)
                .background(on ? Sky.amber : Color.secondary.opacity(0.14))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Kartsız bölüm: içerik zeminde, altında ince çizgi.
    private func section<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .font(.sky(17))
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
    }

    // MARK: Hatırlatmalar

    private var reminders: some View {
        section {
            SectionLabel(L("Hatırlatmalar"))
            Toggle(L("Sahur için uyandır"), isOn: Binding(
                get: { model.ramadanNotifications.sahurMinutesBefore != nil },
                set: { model.ramadanNotifications.sahurMinutesBefore = $0 ? 45 : nil }
            ))
            if let minutes = model.ramadanNotifications.sahurMinutesBefore {
                HStack {
                    Text(L("İmsaktan önce"))
                    Spacer()
                    Picker(L("İmsaktan önce"), selection: Binding(
                        get: { minutes },
                        set: { model.ramadanNotifications.sahurMinutesBefore = $0 }
                    )) {
                        ForEach([20, 30, 45, 60, 90], id: \.self) { Text(L("\($0) dk önce")).tag($0) }
                    }
                    .tint(.primary)
                }
            }
            Toggle(L("Kadir Gecesi hatırlatması"), isOn: $model.ramadanNotifications.kadirReminder)
            Text(L("Uyandırma, sesli bir bildirimdir. Telefonunuz sessizdeyse ses çıkmayabilir."))
                .font(.sky(14, relativeTo: .footnote)).foregroundStyle(.secondary)
        }
        .tint(Sky.day)
    }

    // MARK: Aile: hatim ve iftar sofrası

    private var family: some View {
        NavigationLink {
            FamilyView()
        } label: {
            SkyRow(title: L("Aileyle Ramazan")) {
                Text(model.iftarTable.isEnabled ? L("İftar sofrası kilidi açık")
                     : L("Cüzleri ailenize dağıtın; iftar vakti telefonlar kilitlensin, sofrada birlikte olun."))
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: Kaza orucu

    private func kaza(days: [DayKey]) -> some View {
        let pending = model.ramadan.pendingKaza(in: days).count
        return section {
            HStack(alignment: .firstTextBaseline) {
                SectionLabel(L("Kaza orucu"))
                Text(L("\(model.kaza[.oruc]) gün")).font(.sky(22, .heavy, relativeTo: .title2))
            }
            if pending > 0 {
                choice(L("Tutamadığım \(pending) günü kazaya ekle"), on: true) {
                    let n = model.moveMissedFastsToKaza()
                    movedMessage = L("\(n) gün kaza orucuna eklendi.")
                }
            }
            if let movedMessage {
                Text(movedMessage).font(.sky(14, relativeTo: .footnote)).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: İmsakiye ve oruç takvimi

    private func calendar(times: [DailyPrayerTimes]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(L("İmsakiye ve oruç takvimi"))
                .padding(.horizontal, 22)
                .padding(.top, 20)
                .padding(.bottom, 10)
            ForEach(Array(times.enumerated()), id: \.element.day) { index, t in
                row(index: index, times: t)
                Rectangle().fill(Sky.line).frame(height: 1)
            }
        }
    }

    private func row(index: Int, times t: DailyPrayerTimes) -> some View {
        let state = model.ramadan.fasts[t.day]
        let isToday = t.day == model.today
        let teravih = model.ramadan.teravih.contains(t.day)
        return HStack(spacing: Spacing.s) {
            Text("\(index + 1)")
                .font(.sky(20, .heavy, relativeTo: .title3))
                .monospacedDigit()
                .frame(minWidth: 32, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(TurkishDate.short(t.day, calendar: model.calendar)).font(.sky(16, .semibold, relativeTo: .callout))
                Text(AppLanguage.timeRange(TurkishDate.time(t.imsak, calendar: model.calendar), TurkishDate.time(t.aksam, calendar: model.calendar)))
                    .font(.sky(15, relativeTo: .subheadline))
                    .foregroundStyle(isToday ? Sky.ink : .secondary)
            }
            Spacer(minLength: 0)
            if t.day <= model.today {
                Button {
                    model.ramadan.toggleTeravih(t.day)
                } label: {
                    Image(systemName: teravih ? "moon.stars.fill" : "moon.stars")
                        .foregroundStyle(isToday ? Sky.ink : teravih ? Sky.nightMark : Color.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(teravih ? L("Teravih kılındı") : L("Teravih kıldım"))
                Menu {
                    Button(L("Tuttum")) { model.ramadan.setFast(.kept, on: t.day) }
                    Button(L("Tutamadım")) { model.ramadan.setFast(.missed, on: t.day) }
                    Button(L("Mazeretliyim")) { model.ramadan.setFast(.excused, on: t.day) }
                    if state != nil { Button(L("Temizle"), role: .destructive) { model.ramadan.setFast(nil, on: t.day) } }
                } label: {
                    Image(systemName: symbol(state))
                        .font(.title2)
                        .foregroundStyle(isToday ? Sky.ink : color(state))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(label(state))
            }
        }
        .foregroundStyle(isToday ? Sky.ink : Color.primary)
        .padding(.leading, 22)
        .padding(.trailing, 12)
        .frame(minHeight: 60)
        .background(isToday ? Sky.amber : .clear)
    }

    private func symbol(_ s: FastState?) -> String {
        switch s {
        case .kept?: return "checkmark.circle.fill"
        case .missed?: return "xmark.circle.fill"
        case .excused?: return "minus.circle.fill"
        case nil: return "circle"
        }
    }

    private func color(_ s: FastState?) -> Color {
        switch s {
        case .kept?: return Sky.nightMark
        case .missed?: return Sky.sunset
        case .excused?: return .secondary
        case nil: return Color.secondary.opacity(0.5)
        }
    }

    private func label(_ s: FastState?) -> String {
        switch s {
        case .kept?: return L("Oruç tutuldu")
        case .missed?: return L("Oruç tutulamadı")
        case .excused?: return L("Mazeretli")
        case nil: return L("Oruç durumunu seç")
        }
    }
}
