import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

/// Ana ekran: bugünün tarihi (miladi ve hicri), sıradaki vakte geri sayım,
/// günün altı vakti, kilit durumu ve haftalık seri.
struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @State private var showLocations = false
    @State private var showLockSetup = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let now = context.date
                let moment = PrayerMoment(now: now, today: model.todayTimes, tomorrow: model.tomorrowTimes)
                ScrollView {
                    VStack(spacing: Spacing.m) {
                        header(now: now)
                        if let moment { hero(moment, now: now) }
                        timesCard(moment)
                        lockCard
                        streakCard
                    }
                    .padding(Spacing.m)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Namaz Kilidi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                }
            }
            .sheet(isPresented: $showLocations) { LocationPickerView() }
            .sheet(isPresented: $showLockSetup) { LockSetupView() }
        }
    }

    // MARK: Başlık: şehir ve tarih

    private func header(now: Date) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Button {
                showLocations = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.circle.fill")
                    Text(model.location.name).font(.title3.weight(.semibold))
                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            HStack(spacing: Spacing.s) {
                Label(TurkishDate.gregorian(now, calendar: model.calendar), systemImage: "calendar")
                Text("·")
                Label(TurkishDate.hijri(now, timeZone: model.calendar.timeZone), systemImage: "moon")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .labelStyle(CompactLabelStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Sıradaki vakit

    private func hero(_ moment: PrayerMoment, now: Date) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Image(systemName: moment.next.symbol)
                Text("\(moment.next.title) vaktine")
                Spacer()
                Text(TurkishDate.time(moment.nextDate, calendar: model.calendar))
                    .monospacedDigit()
            }
            .font(.headline)
            .foregroundStyle(.white.opacity(0.9))

            Text(timerInterval: now...max(now, moment.nextDate), countsDown: true)
                .font(.system(size: 52, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)

            ProgressView(value: moment.progress(at: now))
                .tint(.white)
                .background(Color.white.opacity(0.25), in: Capsule())

            if let current = moment.current {
                Text("Şu an \(current.title) vakti")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .padding(Spacing.m + 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [theme.accent, theme.accent.opacity(0.75)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: Spacing.radius + 4)
        )
    }

    // MARK: Günün vakitleri

    private func timesCard(_ moment: PrayerMoment?) -> some View {
        VStack(spacing: 0) {
            if let times = model.todayTimes {
                ForEach(TimeSlot.allCases, id: \.self) { slot in
                    timeRow(slot, times: times, isCurrent: moment?.current == slot)
                    if slot != .yatsi { Divider().padding(.leading, 52) }
                }
            } else {
                Text("Vakitler hesaplanıyor…").foregroundStyle(.secondary).padding()
            }
        }
        .padding(.vertical, Spacing.xs)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: Spacing.radius))
    }

    private func timeRow(_ slot: TimeSlot, times: DailyPrayerTimes, isCurrent: Bool) -> some View {
        let prayer = slot.prayer
        let done = prayer.map { model.log.isCompleted($0, on: times.day) } ?? false
        return HStack(spacing: Spacing.m) {
            Image(systemName: slot.symbol)
                .foregroundStyle(isCurrent ? theme.accent : .secondary)
                .frame(width: 24)
            Text(slot.title).font(isCurrent ? .body.weight(.semibold) : .body)
            Spacer()
            Text(TurkishDate.time(slot.date(in: times), calendar: model.calendar))
                .monospacedDigit()
                .font(isCurrent ? .body.weight(.semibold) : .body)
            if let prayer {
                Button {
                    model.toggleCompleted(prayer)
                } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(done ? theme.accent : Color(.tertiaryLabel))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(done ? "\(prayer.displayName) kılındı" : "\(prayer.displayName) kıldım olarak işaretle")
            } else {
                Image(systemName: "circle").font(.title3).hidden()
            }
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: 48)
        .background(isCurrent ? theme.accentSoft : .clear)
    }

    // MARK: Kilit durumu

    @ViewBuilder private var lockCard: some View {
        Card {
            if !model.isLockReady {
                HStack(alignment: .top, spacing: Spacing.m) {
                    Image(systemName: "lock.open").font(.title2).foregroundStyle(theme.accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Kilit henüz kurulmadı").font(.headline)
                        Text("Vakitler çalışıyor. İsterseniz vakit girince uygulamaları kilitleyebiliriz.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                SecondaryButton("Kilidi kur") { showLockSetup = true }
            } else if let lock = model.activeLock {
                Label("\(lock.prayer.displayName) vakti: uygulamalar kilitli", systemImage: "lock.fill")
                    .font(.headline)
                Text("Kıldıktan sonra yukarıdaki listeden işaretleyin, kilit hemen açılır.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if model.settings.isPaused(at: Date()), let until = model.settings.pausedUntil {
                Label("Kilitler duraklatıldı", systemImage: "pause.circle.fill").font(.headline)
                Text("\(until.formatted(date: .abbreviated, time: .shortened)) tarihine kadar")
                    .font(.footnote).foregroundStyle(.secondary)
                SecondaryButton("Şimdi devam et") { model.resume() }
            } else if let next = model.upcomingLocks().first {
                Label("Sıradaki kilit: \(next.prayer.displayName)", systemImage: "lock")
                    .font(.headline)
                Text("\(TurkishDate.time(next.start, calendar: model.calendar)) – \(TurkishDate.time(next.end, calendar: model.calendar))")
                    .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            } else {
                Label("Açık kilit vakti yok", systemImage: "lock.open").font(.headline)
                Text("Ayarlar'dan kilitlenecek vakitleri seçebilirsiniz.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Seri

    private var streakCard: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Seri").font(.subheadline).foregroundStyle(.secondary)
                    Text("\(model.streak) gün").font(.title2.bold())
                }
                Spacer()
                Image(systemName: "flame.fill").font(.title).foregroundStyle(.orange)
            }
            HStack(spacing: 0) {
                ForEach(model.lastSevenDays(), id: \.self) { item in
                    VStack(spacing: 6) {
                        DayDot(done: item.done, total: item.total, accent: theme.accent)
                        Text(weekdayShort(item.day)).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Text("Haftada bir kaçırılan vakit seriyi bozmaz.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func weekdayShort(_ day: DayKey) -> String {
        guard let date = day.startDate(calendar: model.calendar) else { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.timeZone = model.calendar.timeZone
        f.dateFormat = "EEEEEE"
        return f.string(from: date)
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
        .accessibilityLabel("\(total) vakitten \(done) kılındı")
    }
}

struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.caption)
            configuration.title
        }
    }
}
