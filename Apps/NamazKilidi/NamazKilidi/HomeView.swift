import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

/// Bugün sekmesi: günün altı vakti gökyüzünün renklerinde tam genişlik şeritler.
/// İçinde bulunulan vakit büyür ve sıradaki vakte kalanı gösterir.
struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var weather: WeatherModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showLocations = false
    @State private var showLockSetup = false
    @State private var showSettings = false
    @State private var showWeather = false
    /// Kullanıcının açtığı vakit; `nil` ise içinde bulunulan vakit açıktır.
    @State private var opened: TimeSlot?

    enum HomeRoute: Hashable { case religiousDays, ramadan }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                GeometryReader { geo in
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        ScrollView {
                            VStack(spacing: 0) {
                                // Altında devamı olduğu görünsün diye ilk satırın başı ekranda kalır.
                                bands(now: context.date)
                                    .frame(minHeight: max(0, geo.size.height - 62))
                                more(now: context.date)
                            }
                        }
                    }
                }
            }
            .background(Sky.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .religiousDays: ReligiousDaysView()
                case .ramadan: RamadanView()
                }
            }
        }
        .task(id: model.location) { await weather.refresh(for: model.location) }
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

    // MARK: Üst satır

    /// Apple'ın hava durumu kuralı: sıcaklığın yanında küçük Apple Weather işareti; kaynak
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
        HStack(spacing: Spacing.m) {
            Button { showLocations = true } label: {
                HStack(spacing: 6) {
                    Text(model.location.name)
                        .font(.sky(22, .heavy, relativeTo: .title2))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold))
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(L("Şehir: \(model.location.name). Değiştir"))
            Spacer(minLength: 0)
            if let w = weather.current {
                Button { showWeather = true } label: {
                    VStack(spacing: 1) {
                        HStack(spacing: 4) {
                            Image(systemName: w.symbol).symbolRenderingMode(.hierarchical)
                            Text("\(w.temperature)°").monospacedDigit()
                        }
                        .font(.sky(17, .bold))
                        weatherMark
                    }
                    .frame(minWidth: 44, minHeight: 48)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(L("Hava \(w.temperature) derece, \(w.condition). Kaynak Apple Weather"))
            } else if weather.failed {
                Button { showWeather = true } label: {
                    Image(systemName: "icloud.slash").foregroundStyle(.secondary).frame(width: 44, height: 48).contentShape(Rectangle())
                }
                .accessibilityLabel(L("Hava durumu alınamadı"))
            }
            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill").font(.title3).frame(width: 44, height: 48).contentShape(Rectangle())
            }
            .accessibilityLabel(L("Ayarlar"))
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.leading, 22)
        .padding(.trailing, 12)
        .padding(.bottom, 4)
    }

    // MARK: Vakit şeritleri

    @ViewBuilder private func bands(now: Date) -> some View {
        if let times = model.todayTimes, let moment = PrayerMoment(now: now, today: times, tomorrow: model.tomorrowTimes) {
            // Gece yarısından imsağa kadar dünkü yatsı vakti sürer.
            let current = moment.current ?? .yatsi
            let open = opened ?? current
            VStack(spacing: 0) {
                ForEach(TimeSlot.allCases, id: \.self) { slot in
                    VStack(alignment: .leading, spacing: 0) {
                        bandRow(slot, times: times, now: now, isOpen: slot == open, isCurrent: slot == current)
                        if slot == open {
                            detail(slot, times: times, moment: moment, now: now, isCurrent: slot == current)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: slot == open ? .infinity : nil, alignment: .top)
                    .foregroundStyle(slot.onColor)
                    .background(slot.color)
                }
            }
        } else {
            Text(L("Vakitler hesaplanıyor…")).font(.sky(18)).foregroundStyle(.secondary).padding(40)
        }
    }

    private func bandRow(_ slot: TimeSlot, times: DailyPrayerTimes, now: Date, isOpen: Bool, isCurrent: Bool) -> some View {
        let start = slot.date(in: times)
        return HStack(spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { opened = isCurrent || isOpen ? nil : slot }
            } label: {
                HStack {
                    Text(slot.title)
                    Spacer(minLength: Spacing.s)
                    Text(TurkishDate.time(start, calendar: model.calendar))
                }
                .font(.sky(22, .bold, relativeTo: .title2))
                .padding(.leading, 22)
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            if let prayer = slot.prayer, start <= now {
                let done = model.log.isCompleted(prayer, on: times.day)
                Button { model.toggleCompleted(prayer) } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 27, weight: .semibold))
                        .frame(width: 66, height: 56)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(done ? L("\(prayer.displayName) kılındı") : L("\(prayer.displayName) kıldım"))
            } else {
                Color.clear.frame(width: 66, height: 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func detail(_ slot: TimeSlot, times: DailyPrayerTimes, moment: PrayerMoment, now: Date, isCurrent: Bool) -> some View {
        let start = slot.date(in: times)
        let isRamadan = RamadanCalendar.isRamadan(model.today)
        let target: Date? = isCurrent ? moment.nextDate : start > now ? start : nil
        let aim = isCurrent ? moment.next : slot
        return VStack(alignment: .leading, spacing: Spacing.lines(2)) {
            if let target {
                Text(timerInterval: now...max(now, target), countsDown: true)
                    .environment(\.locale, AppLanguage.timerLocale)
                    .font(.custom("Schibsted Grotesk", fixedSize: 100).weight(.heavy))
                    .tracking(-1)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .frame(maxHeight: 112)
                Text(isRamadan && aim == .aksam ? L("İftara kalan")
                     : isRamadan && aim == .imsak ? L("Sahurun bitmesine kalan") : L("\(aim.title) vaktine kalan"))
                    .font(.sky(20, .semibold, relativeTo: .title3))
            } else {
                Text(L("Bu vakit çıktı")).font(.sky(34, .heavy, relativeTo: .largeTitle))
            }
            Spacer(minLength: Spacing.m)
            HStack(alignment: .bottom, spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.lines(2)) {
                    Text(TurkishDate.gregorian(now, calendar: model.calendar))
                    Text(model.hijriToday)
                }
                Spacer(minLength: 0)
                if let lock = lockLine(for: slot, now: now) {
                    Text(lock).multilineTextAlignment(.trailing)
                }
            }
            .font(.sky(16, relativeTo: .callout))
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Açık şeritte o vaktin kilidi; içinde bulunulan vakitte süren ya da sıradaki kilit.
    private func lockLine(for slot: TimeSlot, now: Date) -> String? {
        guard AppConfig.lockFeatureEnabled, model.isLockReady else { return nil }
        if let lock = model.activeLock { return L("\(lock.prayer.displayName) vakti: uygulamalar kilitli") }
        if model.settings.isPaused(at: now) { return L("Kilitler duraklatıldı") }
        let next = opened == nil ? model.upcomingLocks().first
            : model.upcomingLocks(limit: 6).first { $0.prayer == slot.prayer && model.calendar.isDate($0.start, inSameDayAs: now) }
        guard let next else { return nil }
        let range = AppLanguage.timeRange(TurkishDate.time(next.start, calendar: model.calendar), TurkishDate.time(next.end, calendar: model.calendar))
        return L("Kilit") + "\n" + range
    }

    // MARK: Şeritlerin altı

    private func more(now: Date) -> some View {
        VStack(spacing: 0) {
            if let verse = quran.dailyVerse(for: model.today) {
                SkyRow(title: L("Günün ayeti"), showsArrow: false) {
                    if let meal = verse.meal {
                        Text(meal)
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .environment(\.layoutDirection, quran.dailyPack?.isRightToLeft == true ? .rightToLeft : .leftToRight)
                    } else {
                        Text(verse.arabic)
                            .font(.mushaf(24))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .environment(\.layoutDirection, .rightToLeft)
                    }
                    Text("\(Surahs.names[verse.surah - 1]) \(verse.number)")
                    if verse.meal != nil, let pack = quran.dailyPack {
                        MealCredit(pack: pack).font(.sky(13, relativeTo: .caption))
                    }
                }
            }
            NavigationLink(value: HomeRoute.ramadan) { ramadanRow(now: now) }
            if let next = model.religiousDays().first {
                NavigationLink(value: HomeRoute.religiousDays) {
                    SkyRow(title: next.name) {
                        Text("\(TurkishDate.short(next.day, calendar: model.calendar)), \(next.hijri.text)")
                    }
                }
            }
            if AppConfig.lockFeatureEnabled, !model.isLockReady {
                Button { showLockSetup = true } label: {
                    SkyRow(title: L("Kilidi kur")) { Text(L("Kilit henüz kurulmadı. Vakitler kilit olmadan da çalışır.")) }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func ramadanRow(now: Date) -> some View {
        let days = model.ramadanDays
        var title = L("Ramazan"), text = L("İmsakiye, oruç takvimi ve sahur uyandırması")
        if let index = days.firstIndex(of: model.today), let t = model.todayTimes {
            title = now >= t.imsak && now < t.aksam ? L("İftar \(TurkishDate.time(t.aksam, calendar: model.calendar))") : L("\(index + 1). gün")
        } else if let first = days.first, let a = model.today.startDate(calendar: model.calendar),
                  let b = first.startDate(calendar: model.calendar) {
            title = L("Ramazan'a \(model.calendar.dateComponents([.day], from: a, to: b).day ?? 0) gün")
            text = L("\(TurkishDate.short(first, calendar: model.calendar)) · imsakiye hazır")
        }
        return SkyRow(title: title) { Text(text) }
    }
}
