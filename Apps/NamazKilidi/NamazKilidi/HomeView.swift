import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

/// Vakitler sekmesi: şehir, gökyüzü yayı ve geri sayım, günün altı vakti, kilit özeti.
struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @State private var showLocations = false
    @State private var showLockSetup = false
    @State private var showSettings = false
    @State private var showWeather = false
    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var weather: WeatherModel

    var body: some View {
        NavigationStack {
            content
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: HomeRoute.self) { route in
                    switch route {
                    case .religiousDays: ReligiousDaysView()
                    case .ramadan: RamadanView()
                    case .lock: LockTabView()
                    }
                }
        }
        .task(id: model.location) { await weather.refresh(for: model.location) }
    }

    enum HomeRoute: Hashable { case religiousDays, lock, ramadan }

    private var content: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let moment = PrayerMoment(now: now, today: model.todayTimes, tomorrow: model.tomorrowTimes)
            ScrollView {
                VStack(spacing: Spacing.m - 4) {
                    header
                    if let moment {
                        SkyCard(
                            now: now,
                            arc: SkyArc(now: now, yesterday: model.yesterdayTimes, today: model.todayTimes, tomorrow: model.tomorrowTimes),
                            today: model.todayTimes,
                            next: moment.next,
                            nextDate: moment.nextDate,
                            dateLine: "\(TurkishDate.gregorian(now, calendar: model.calendar)) · \(model.hijriToday)",
                            calendar: model.calendar
                        )
                    }
                    timesCard(moment, now: now)
                    if let verse = quran.dailyVerse(for: model.today) { verseCard(verse) }
                    NavigationLink(value: HomeRoute.ramadan) { ramadanCard(now: now) }
                        .buttonStyle(.plain)
                    NavigationLink(value: HomeRoute.religiousDays) { religiousCard }
                        .buttonStyle(.plain)
                    if AppConfig.lockFeatureEnabled {
                        NavigationLink(value: HomeRoute.lock) { lockSummary }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.l)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .sheet(isPresented: $showLocations) { LocationPickerView() }
        .sheet(isPresented: $showLockSetup) { LockSetupView() }
        .sheet(isPresented: $showWeather) { WeatherSheet() }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(L("Bitti")) { showSettings = false }
                        }
                    }
            }
        }
    }

    // MARK: Başlık

    /// Apple'ın hava durumu kuralı: hava çipinde küçük Apple Weather işareti; kaynak
    /// bağlantısı hava ayrıntısında. İşaret yüklenmezse yazı gösterilmez.
    @ViewBuilder private var weatherMark: some View {
        if let mark = colorScheme == .dark ? weather.attributionLogoDark : weather.attributionLogoLight {
            AsyncImage(url: mark) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Color.clear
            }
            .frame(width: 30, height: 8)
            .accessibilityHidden(true)
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Button {
                showLocations = true
            } label: {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "sun.horizon.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(theme.sun, theme.accent)
                    Text(model.location.name.uppercased(with: AppLanguage.locale))
                        .font(.subheadline.weight(.semibold))
                        .tracking(0.8)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Şehir: \(model.location.name). Değiştir"))
            Spacer()
            if let w = weather.current {
                Button {
                    showWeather = true
                } label: {
                    // Apple'ın kuralı: Apple Weather işareti hava çipinin içinde, sıcaklığın altında.
                    VStack(spacing: 1) {
                        HStack(spacing: 4) {
                            Image(systemName: w.symbol).symbolRenderingMode(.multicolor)
                            Text("\(w.temperature)°").monospacedDigit()
                        }
                        weatherMark
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(theme.card, in: Capsule())
                    .overlay(Capsule().stroke(theme.track.opacity(0.6), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Hava \(w.temperature) derece, \(w.condition). Kaynak Apple Weather"))
            } else if weather.failed {
                Button {
                    showWeather = true
                } label: {
                    Image(systemName: "icloud.slash")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 40, height: 40)
                        .background(theme.card, in: Circle())
                        .overlay(Circle().stroke(theme.track.opacity(0.6), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Hava durumu alınamadı"))
            }
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.body.weight(.medium))
                    .frame(width: 40, height: 40)
                    .background(theme.card, in: Circle())
                    .overlay(Circle().stroke(theme.track.opacity(0.6), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Ayarlar"))
        }
        .padding(.top, Spacing.s)
    }

    // MARK: Günün vakitleri

    private func timesCard(_ moment: PrayerMoment?, now: Date) -> some View {
        VStack(spacing: 0) {
            if let times = model.todayTimes {
                ForEach(TimeSlot.allCases, id: \.self) { slot in
                    let isCurrent = moment?.current == slot
                    timeRow(slot, times: times, now: now, isCurrent: isCurrent, progress: isCurrent ? (moment?.progress(at: now) ?? 0) : nil)
                    if slot != .yatsi && !isCurrent && moment?.current != TimeSlot.allCases.after(slot) {
                        Divider().padding(.leading, 56).padding(.trailing, Spacing.m)
                    }
                }
            } else {
                Text(L("Vakitler hesaplanıyor…")).foregroundStyle(.secondary).padding()
            }
        }
        .padding(Spacing.s)
        .background(theme.card, in: RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous).stroke(theme.track.opacity(0.6), lineWidth: 0.5))
    }

    private func timeRow(_ slot: TimeSlot, times: DailyPrayerTimes, now: Date, isCurrent: Bool, progress: Double?) -> some View {
        let start = slot.date(in: times)
        let passed = start <= now
        let isPastSlot = passed && !isCurrent
        return VStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.m) {
                Image(systemName: slot.symbol)
                    .symbolRenderingMode(.hierarchical)
                    .font(.body)
                    .frame(width: 26)
                Text(slot.title)
                    .font(.title3.weight(isCurrent ? .semibold : .regular))
                Spacer()
                Text(TurkishDate.time(start, calendar: model.calendar))
                    .font(.title3.weight(isCurrent ? .semibold : .medium))
                    .monospacedDigit()
                if let prayer = slot.prayer, passed {
                    let done = model.log.isCompleted(prayer, on: times.day)
                    Button {
                        model.toggleCompleted(prayer)
                    } label: {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(done ? theme.accent : Color.secondary.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(done ? L("\(prayer.displayName) kılındı") : L("\(prayer.displayName) kıldım"))
                }
            }
            .foregroundStyle(isCurrent ? theme.accent : (isPastSlot ? Color.secondary : Color.primary))
            if let progress {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.track)
                        Capsule().fill(theme.accent).frame(width: max(6, geo.size.width * progress))
                    }
                }
                .frame(height: 5)
            }
        }
        .padding(.horizontal, Spacing.s + 4)
        .padding(.vertical, isCurrent ? Spacing.m - 2 : Spacing.m - 4)
        .background(isCurrent ? theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Günün ayeti ve dini günler

    private func verseCard(_ verse: Ayah) -> some View {
        Card {
            SectionLabel(L("Günün ayeti"), trailing: "\(Surahs.names[verse.surah - 1]) · \(verse.number)")
            if let meal = verse.meal {
                Text(meal)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, quran.selectedPack?.isRightToLeft == true ? .rightToLeft : .leftToRight)
            } else {
                Text(verse.arabic)
                    .font(.title3)
                    .lineSpacing(8)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, .rightToLeft)
            }
        }
    }

    @ViewBuilder private func ramadanCard(now: Date) -> some View {
        let days = model.ramadanDays
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel(L("Ramazan"))
                    if let index = days.firstIndex(of: model.today), let t = model.todayTimes {
                        let fasting = now >= t.imsak && now < t.aksam
                        Text(fasting ? L("İftar \(TurkishDate.time(t.aksam, calendar: model.calendar))") : L("\(index + 1). gün"))
                            .font(.headline).foregroundStyle(.primary)
                        Text(L("İmsakiye, oruç takvimi ve sahur uyandırması"))
                            .font(.footnote).foregroundStyle(.secondary)
                    } else if let first = days.first, let a = model.today.startDate(calendar: model.calendar),
                              let b = first.startDate(calendar: model.calendar) {
                        Text(L("Ramazan'a \(model.calendar.dateComponents([.day], from: a, to: b).day ?? 0) gün"))
                            .font(.headline).foregroundStyle(.primary)
                        Text(L("\(TurkishDate.short(first, calendar: model.calendar)) · imsakiye hazır"))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "moon.stars.fill").font(.title2).foregroundStyle(theme.sun)
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder private var religiousCard: some View {
        let next = model.religiousDays().first
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel(L("Dini günler"))
                    if let next {
                        Text(next.name).font(.headline).foregroundStyle(.primary)
                        Text("\(TurkishDate.short(next.day, calendar: model.calendar)) · \(next.hijri.text)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: Kilit özeti

    @ViewBuilder private var lockSummary: some View {
        Card {
            HStack {
                SectionLabel(L("Kilit"))
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            if !model.isLockReady {
                HStack(spacing: Spacing.m) {
                    Text(L("Kilit henüz kurulmadı. Vakitler kilit olmadan da çalışır."))
                        .font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Kur")) { showLockSetup = true }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Spacing.m).padding(.vertical, Spacing.s)
                        .background(theme.accentSoft, in: Capsule())
                        .foregroundStyle(theme.accent)
                }
            } else if let lock = model.activeLock {
                Label(L("\(lock.prayer.displayName) vakti: uygulamalar kilitli"), systemImage: "lock.fill")
                    .font(.subheadline.weight(.semibold))
            } else if model.settings.isPaused(at: Date()) {
                Label(L("Kilitler duraklatıldı"), systemImage: "pause.circle.fill").font(.subheadline.weight(.semibold))
            } else if let next = model.upcomingLocks().first {
                Label(L("Sıradaki kilit \(next.prayer.displayName), \(TurkishDate.time(next.start, calendar: model.calendar)) – \(TurkishDate.time(next.end, calendar: model.calendar))"),
                      systemImage: "lock")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            } else {
                Text(L("Açık kilit vakti yok.")).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

extension Array where Element == TimeSlot {
    func after(_ slot: TimeSlot) -> TimeSlot? {
        guard let i = firstIndex(of: slot), i + 1 < count else { return nil }
        return self[i + 1]
    }
}

/// Günün ne kadarının kılındığını gösteren küçük halka.
struct DayDot: View {
    let done: Int
    let total: Int
    let accent: Color

    var body: some View {
        let ratio = total == 0 ? 0 : Double(done) / Double(total)
        ZStack {
            Circle().stroke(accent.opacity(0.18), lineWidth: 4)
            Circle()
                .trim(from: 0, to: ratio)
                .stroke(accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if ratio >= 1 {
                Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(accent)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityLabel(L("\(total) vakitten \(done) kılındı"))
    }
}
