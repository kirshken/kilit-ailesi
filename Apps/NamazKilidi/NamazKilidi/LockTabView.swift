import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

/// Kilit sekmesi: kilidin durumu, kilitlenen uygulamalar ve haftalık seri.
struct LockTabView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var family: FamilyStore
    @Environment(\.kilitTheme) private var theme
    @State private var showLockSetup = false
    @State private var showPicker = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text(L("Kilit")).font(.title2.bold()).padding(.top, Spacing.s)
                statusCard
                streakCard
            }
            .padding(.horizontal, Spacing.m)
            .padding(.bottom, Spacing.l)
        }
        .background(theme.background.ignoresSafeArea())
        .sheet(isPresented: $showLockSetup) { LockSetupView() }
        .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
    }

    @ViewBuilder private var statusCard: some View {
        Card {
            SectionLabel(L("Durum"))
            if !model.isLockReady {
                HStack(alignment: .top, spacing: Spacing.m) {
                    Image(systemName: "lock.open").font(.title2).foregroundStyle(theme.accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Kilit henüz kurulmadı")).font(.headline)
                        Text(L("Vakit girince seçtiğiniz uygulamaları kilitleyebiliriz. Kurulum bir dakika sürer."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                PrimaryButton(L("Kilidi kur")) { showLockSetup = true }
            } else {
                if let lock = model.activeLock {
                    Label(lock.kind == .iftarTable ? L("İftar sofrası: uygulamalar kilitli") : L("\(lock.prayer.displayName) vakti: uygulamalar kilitli"),
                          systemImage: "lock.fill").font(.headline)
                    Text(lock.kind == .iftarTable ? L("Sofra vakti bitince kilit kendiliğinden açılır.")
                                                  : L("Kıldıktan sonra Vakitler'de işaretleyin, kilit hemen açılır."))
                        .font(.footnote).foregroundStyle(.secondary)
                } else if model.settings.isPaused(at: Date()), let until = model.settings.pausedUntil {
                    Label(L("Kilitler duraklatıldı"), systemImage: "pause.circle.fill").font(.headline)
                    Text(L("\(until.formatted(date: .abbreviated, time: .shortened)) tarihine kadar"))
                        .font(.footnote).foregroundStyle(.secondary)
                    if !model.isManagedByParent {
                        SecondaryButton(L("Şimdi devam et")) { model.resume() }
                    }
                } else if let next = model.upcomingLocks().first {
                    Label(next.kind == .iftarTable ? L("Sıradaki kilit: İftar sofrası") : L("Sıradaki kilit: \(next.prayer.displayName)"),
                          systemImage: "lock").font(.headline)
                    Text(AppLanguage.timeRange(TurkishDate.time(next.start, calendar: model.calendar), TurkishDate.time(next.end, calendar: model.calendar)))
                        .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                } else {
                    Label(L("Açık kilit vakti yok"), systemImage: "lock.open").font(.headline)
                }
                if family.canChangeSelection {
                    SecondaryButton(L("Kilitlenecek uygulamaları değiştir")) { showPicker = true }
                }
            }
        }
    }

    private var streakCard: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    SectionLabel(L("Seri"))
                    Text(L("\(model.streak) gün")).font(.title2.bold())
                }
                Spacer()
                Image(systemName: "flame.fill").font(.title).foregroundStyle(theme.sun)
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
            Text(L("Haftada bir kaçırılan vakit seriyi bozmaz."))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func weekdayShort(_ day: DayKey) -> String {
        guard let date = day.startDate(calendar: model.calendar) else { return "" }
        let f = DateFormatter()
        f.locale = AppLanguage.locale
        f.timeZone = model.calendar.timeZone
        f.dateFormat = "EEEEEE"
        return f.string(from: date)
    }
}
