import Foundation
import SwiftUI
import FamilyControls
import KilitCore
import KilitBlocking

/// Uygulamanın tek durum modeli: vakitleri hesaplar, kilitleri planlar, ilerlemeyi gösterir.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var hasCompletedOnboarding: Bool
    @Published private(set) var times: [DailyPrayerTimes] = []
    @Published private(set) var log: PrayerLog
    @Published private(set) var streak: Int = 0
    @Published private(set) var location: PrayerLocation
    @Published private(set) var hasChosenLocation: Bool
    @Published private(set) var activeLock: ActiveLock?
    /// Ekran Süresi izni verildi mi. İlk açılışta atlanabilir, Ayarlar'dan sonra verilir.
    @Published private(set) var isAuthorized: Bool = false
    @Published var settings: LockSettings {
        didSet { state.settings = settings; reschedule() }
    }
    @Published var selection: FamilyActivitySelection {
        didSet { selectionStore.save(selection); reschedule() }
    }
    @Published var errorMessage: String?

    private let state = AppConfig.makeState()
    private let selectionStore: SelectionStore
    private let scheduler = LockScheduler()
    private let planner = LockPlanner()
    let calendar = AppConfig.calendar

    init() {
        selectionStore = SelectionStore(store: state.store)
        hasCompletedOnboarding = state.hasCompletedOnboarding
        settings = state.settings
        selection = selectionStore.load()
        log = state.log
        location = state.location
        hasChosenLocation = state.hasChosenLocation
        refresh()
    }

    /// Kilit çalışmaya hazır mı: izin var ve en az bir uygulama seçili.
    var isLockReady: Bool { isAuthorized && hasSelection }

    var hasSelection: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty
    }

    var today: DayKey { DayKey(Date(), calendar: calendar) }

    var todayTimes: DailyPrayerTimes? { times.first { $0.day == today } }

    /// Dün: gece yarısından sonra "akşamdan beri" hesabı için. Önbellekte tutulmaz, anında hesaplanır.
    var yesterdayTimes: DailyPrayerTimes? {
        guard let day = today.adding(days: -1, calendar: calendar) else { return nil }
        return DiyanetCalculator().times(for: day, at: location)
    }

    var hijriToday: String { HijriDate(today)?.text ?? "" }

    func religiousDays() -> [ReligiousDay] {
        ReligiousCalendar.upcoming(from: today, calendar: calendar)
    }

    var tomorrowTimes: DailyPrayerTimes? {
        guard let next = today.adding(days: 1, calendar: calendar) else { return nil }
        return times.first { $0.day == next }
    }

    /// İzni ister; verildiyse `true` döner.
    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            try await KilitAuthorization.request()
            isAuthorized = KilitAuthorization.isApproved
            reschedule()
            return isAuthorized
        } catch {
            isAuthorized = KilitAuthorization.isApproved
            if isAuthorized { return true }
            errorMessage = "Ekran Süresi izni verilmedi. Kilit için bu izin gerekiyor; daha sonra Ayarlar'dan tekrar deneyebilirsiniz."
            return false
        }
    }

    func finishOnboarding() {
        state.hasCompletedOnboarding = true
        hasCompletedOnboarding = true
        reschedule()
    }

    func setLocation(_ newLocation: PrayerLocation) {
        state.location = newLocation
        location = newLocation
        hasChosenLocation = true
        refresh()
    }

    /// Uygulama her öne geldiğinde çağrılır: vakitleri ve kilit planını tazeler.
    func refresh() {
        times = PrayerTimeUpdater(state: state).update(today: today, calendar: calendar)
        log = state.log
        activeLock = state.activeLock
        isAuthorized = KilitAuthorization.isApproved
        streak = StreakCalculator().currentStreak(log: log, enabled: settings.enabledPrayers, today: today, calendar: calendar)
        if hasCompletedOnboarding { reschedule() }
    }

    func reschedule() {
        guard hasCompletedOnboarding else { return }
        guard isLockReady else {
            scheduler.stopAll()
            return
        }
        do {
            try scheduler.schedule(upcomingLocks(limit: LockPlanner.defaultLimit), calendar: calendar)
        } catch {
            errorMessage = "Kilitler planlanamadı: \(error.localizedDescription)"
        }
    }

    func upcomingLocks(limit: Int = 1) -> [LockWindow] {
        planner.windows(from: times, settings: settings, now: Date(), limit: limit)
    }

    func toggleCompleted(_ prayer: Prayer) {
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
        activeLock = nil
    }

    func resume() {
        settings.pausedUntil = nil
    }

    /// Son 7 günde her gün kaç vakit kılındı (en eski gün başta).
    func lastSevenDays() -> [DayProgress] {
        let enabled = settings.enabledPrayers
        return (0..<7).reversed().compactMap { offset in
            guard let day = today.adding(days: -offset, calendar: calendar) else { return nil }
            let done = enabled.intersection(log.completed[day] ?? []).count
            return DayProgress(day: day, done: done, total: enabled.count)
        }
    }
}

struct DayProgress: Hashable {
    let day: DayKey
    let done: Int
    let total: Int
}
