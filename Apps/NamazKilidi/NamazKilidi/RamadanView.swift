import SwiftUI
import KilitCore
import KilitDesign

/// Ramazan ekranı: iftar ve sahur sayacı, sahur uyandırması, imsakiye, oruç ve teravih takibi,
/// tutulamayan günlerin kaza orucuna eklenmesi, Kadir Gecesi hatırlatması.
struct RamadanView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @State private var movedMessage: String?

    var body: some View {
        let days = model.ramadanDays
        let times = model.ramadanTimes()
        TimelineView(.periodic(from: .now, by: 1)) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    header(days: days, now: context.date)
                    countdownCard(times: times, now: context.date)
                    remindersCard
                    if AppConfig.familyFeatureEnabled { familyCard }
                    kazaCard(days: days)
                    calendarCard(times: times)
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.l)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle(L("Ramazan"))
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Başlık

    private func header(days: [DayKey], now: Date) -> some View {
        let today = model.today
        let year = days.first.flatMap { HijriDate($0)?.year }
        return VStack(alignment: .leading, spacing: 4) {
            Text(L("Ramazan \(year.map(String.init) ?? "")")).font(.title2.bold())
            if let index = days.firstIndex(of: today) {
                Text(L("\(index + 1). gün · Hayırlı Ramazanlar")).foregroundStyle(.secondary)
            } else if let first = days.first, let start = first.startDate(calendar: model.calendar),
                      let todayStart = today.startDate(calendar: model.calendar) {
                let left = model.calendar.dateComponents([.day], from: todayStart, to: start).day ?? 0
                Text(L("Ramazan'a \(left) gün · \(TurkishDate.short(first, calendar: model.calendar))"))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, Spacing.s)
    }

    // MARK: İftar ve sahur sayacı

    @ViewBuilder private func countdownCard(times: [DailyPrayerTimes], now: Date) -> some View {
        let today = times.first { $0.day == model.today }
        let tomorrow = model.today.adding(days: 1, calendar: model.calendar).flatMap { d in times.first { $0.day == d } }
        if let today {
            let fasting = now >= today.imsak && now < today.aksam
            let target: Date? = fasting ? today.aksam : (now < today.imsak ? today.imsak : tomorrow?.imsak)
            Card {
                SectionLabel(fasting ? L("İftara kalan") : L("Sahurun bitmesine kalan"))
                if let target {
                    Text(timerInterval: now...max(now, target), countsDown: true)
                        .environment(\.locale, AppLanguage.timerLocale)
                        .font(.system(size: 48, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                HStack {
                    Label(L("İmsak \(TurkishDate.time(today.imsak, calendar: model.calendar))"), systemImage: "moon.haze.fill")
                    Spacer()
                    Label(L("İftar \(TurkishDate.time(today.aksam, calendar: model.calendar))"), systemImage: "sunset.fill")
                }
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Hatırlatmalar

    private var remindersCard: some View {
        Card {
            SectionLabel(L("Hatırlatmalar"))
            Toggle(L("Sahur için uyandır"), isOn: Binding(
                get: { model.ramadanNotifications.sahurMinutesBefore != nil },
                set: { model.ramadanNotifications.sahurMinutesBefore = $0 ? 45 : nil }
            ))
            if let minutes = model.ramadanNotifications.sahurMinutesBefore {
                Picker(L("İmsaktan önce"), selection: Binding(
                    get: { minutes },
                    set: { model.ramadanNotifications.sahurMinutesBefore = $0 }
                )) {
                    ForEach([20, 30, 45, 60, 90], id: \.self) { Text(L("\($0) dk önce")).tag($0) }
                }
            }
            Toggle(L("Kadir Gecesi hatırlatması"), isOn: $model.ramadanNotifications.kadirReminder)
            Text(L("Uyandırma, sesli bir bildirimdir. Telefonunuz sessizdeyse ses çıkmayabilir."))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    // MARK: Aile: hatim ve iftar sofrası

    private var familyCard: some View {
        NavigationLink {
            FamilyView()
        } label: {
            Card {
                SectionLabel(L("Aileyle Ramazan"))
                Label(L("Aile hatmi"), systemImage: "book.closed")
                Label(model.iftarTable.isEnabled ? L("İftar sofrası kilidi açık") : L("İftar sofrası kilidi"),
                      systemImage: "fork.knife")
                Text(L("Cüzleri ailenize dağıtın; iftar vakti telefonlar kilitlensin, sofrada birlikte olun."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: Kaza orucu

    @ViewBuilder private func kazaCard(days: [DayKey]) -> some View {
        let pending = model.ramadan.pendingKaza(in: days).count
        let total = model.kaza[.oruc]
        Card {
            SectionLabel(L("Kaza orucu"))
            Text(L("\(total) gün")).font(.title2.bold())
            if pending > 0 {
                SecondaryButton(L("Tutamadığım \(pending) günü kazaya ekle")) {
                    let n = model.moveMissedFastsToKaza()
                    movedMessage = L("\(n) gün kaza orucuna eklendi.")
                }
            }
            if let movedMessage {
                Text(movedMessage).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: İmsakiye ve oruç takvimi

    private func calendarCard(times: [DailyPrayerTimes]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionLabel(L("İmsakiye ve oruç takvimi"))
            }
            .padding(Spacing.m)
            ForEach(Array(times.enumerated()), id: \.element.day) { index, t in
                row(index: index, times: t)
                if index < times.count - 1 { Divider().padding(.leading, Spacing.m) }
            }
        }
        .padding(.bottom, Spacing.xs)
        .background(theme.card, in: RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous).stroke(theme.track.opacity(0.6), lineWidth: 0.5))
    }

    private func row(index: Int, times t: DailyPrayerTimes) -> some View {
        let state = model.ramadan.fasts[t.day]
        let isToday = t.day == model.today
        let isFuture = t.day > model.today
        let teravih = model.ramadan.teravih.contains(t.day)
        return HStack(spacing: Spacing.s) {
            Text("\(index + 1)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .frame(width: 26)
                .foregroundStyle(isToday ? theme.accent : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(TurkishDate.short(t.day, calendar: model.calendar)).font(.subheadline)
                Text(AppLanguage.timeRange(TurkishDate.time(t.imsak, calendar: model.calendar), TurkishDate.time(t.aksam, calendar: model.calendar)))
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            Spacer()
            if !isFuture {
                Button {
                    model.ramadan.toggleTeravih(t.day)
                } label: {
                    Image(systemName: teravih ? "moon.stars.fill" : "moon.stars")
                        .foregroundStyle(teravih ? theme.accent : Color.secondary)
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
                        .font(.title3)
                        .foregroundStyle(color(state))
                }
                .accessibilityLabel(label(state))
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(isToday ? theme.accentSoft : .clear)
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
        case .kept?: return theme.accent
        case .missed?: return .orange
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
