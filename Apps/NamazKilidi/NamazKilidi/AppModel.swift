import Foundation
import SwiftUI
import FamilyControls
import KilitCore
import KilitBlocking

/// Uygulamanın tek durum modeli: vakitleri yükler, kilitleri planlar, ilerlemeyi gösterir.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var hasCompletedOnboarding: Bool
    @Published private(set) var todayTimes: DailyPrayerTimes?
    @Published private(set) var log: PrayerLog
    @Published private(set) var streak: Int = 0
    @Published var settings: LockSettings {
        didSet { state.settings = settings; reschedule() }
    }
    @Published var selection: FamilyActivitySelection {
        didSet { selectionStore.save(selection) }
    }
    @Published var errorMessage: String?

    private let state = AppConfig.makeState()
    private let selectionStore: SelectionStore
    private let scheduler = LockScheduler()
    private let planner = LockPlanner()
    private let cache: PrayerTimeCache
    private let calendar = AppConfig.calendar

    init() {
        selectionStore = SelectionStore(store: state.store)
        cache = PrayerTimeCache(store: state.store)
        hasCompletedOnboarding = state.hasCompletedOnboarding
        settings = state.settings
        selection = selectionStore.load()
        log = state.log
        refresh()
    }

    var hasSelection: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty
    }

    func requestAuthorization() async {
        do {
            try await KilitAuthorization.request()
        } catch {
            errorMessage = "Ekran Süresi izni verilmedi. Ayarlar'dan tekrar deneyebilirsiniz."
        }
    }

    func finishOnboarding() {
        state.hasCompletedOnboarding = true
        hasCompletedOnboarding = true
        reschedule()
    }

    /// Uygulama her öne geldiğinde çağrılır: vakitleri ve kilit planını tazeler.
    func refresh() {
        let today = DayKey(Date(), calendar: calendar)
        // TODO: Diyanet vakit servisi bağlanınca bu satır kaldırılacak.
        if cache.all().first(where: { $0.day == today }) == nil {
            cache.merge(DemoPrayerTimes.make(from: today, days: 7, calendar: calendar), keepFrom: today)
        }
        todayTimes = cache.all().first { $0.day == today }
        log = state.log
        streak = StreakCalculator().currentStreak(log: log, enabled: settings.enabledPrayers, today: today, calendar: calendar)
        if hasCompletedOnboarding { reschedule() }
    }

    func reschedule() {
        guard hasCompletedOnboarding else { return }
        let windows = planner.windows(from: cache.all(), settings: settings, now: Date())
        do {
            try scheduler.schedule(windows, calendar: calendar)
        } catch {
            errorMessage = "Kilitler planlanamadı: \(error.localizedDescription)"
        }
    }

    func toggleCompleted(_ prayer: Prayer) {
        let today = DayKey(Date(), calendar: calendar)
        var current = state.log
        if current.isCompleted(prayer, on: today) {
            current.unmark(prayer, on: today)
        } else {
            current.markCompleted(prayer, on: today)
            if state.activeLock?.prayer == prayer {
                ShieldController().clear()
                state.activeLock = nil
            }
        }
        state.log = current
        refresh()
    }

    func pause(hours: Int) {
        settings.pausedUntil = Date().addingTimeInterval(TimeInterval(hours * 3600))
        ShieldController().clear()
        state.activeLock = nil
    }

    func resume() {
        settings.pausedUntil = nil
    }

    /// Bir sonraki vakit ve başlangıç anı.
    var nextPrayer: (prayer: Prayer, date: Date)? {
        guard let t = todayTimes else { return nil }
        let now = Date()
        return Prayer.allCases
            .map { (prayer: $0, date: t.start(of: $0)) }
            .first { $0.date > now }
    }
}
