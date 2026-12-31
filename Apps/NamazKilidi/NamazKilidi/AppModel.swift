import Foundation
import SwiftUI
import UIKit
import FamilyControls
import WidgetKit
import UserNotifications
import KilitCore
import KilitBlocking
import KilitDesign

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
        didSet { state.settings = settings; reschedule(); WidgetCenter.shared.reloadTimelines(ofKind: "KilitDurumu") }
    }
    @Published var selection: FamilyActivitySelection {
        didSet { selectionStore.save(selection); reschedule(); FamilyStore.current?.selectionChanged() }
    }
    /// İftar sofrası kilidi (aile modunda, Ramazan'da).
    @Published var iftarTable: IftarTableSettings {
        didSet { state.iftarTable = iftarTable; reschedule(); WidgetCenter.shared.reloadAllTimelines() }
    }
    @Published var errorMessage: String?
    /// Vakit hesap yöntemi, ikindi görüşü ve dakika ayarları.
    @Published var calculation: CalculationSettings {
        didSet { state.calculation = calculation; refresh(); WidgetCenter.shared.reloadAllTimelines() }
    }
    @Published var notificationSettings: NotificationSettings {
        didSet { state.notifications = notificationSettings; rescheduleNotifications() }
    }
    @Published var kaza: KazaLog {
        didSet { state.kaza = kaza; WidgetCenter.shared.reloadTimelines(ofKind: "KazaTakibi"); WidgetCenter.shared.reloadTimelines(ofKind: "OrucTakvimi") }
    }
    /// Günlük hedefler ve gün içindeki sayılar.
    @Published var goals: GoalBook {
        didSet { state.goals = goals }
    }
    @Published var zikir: ZikirState {
        didSet { state.zikir = zikir }
    }
    @Published var ramadan: RamadanLog {
        didSet { state.ramadan = ramadan; WidgetCenter.shared.reloadTimelines(ofKind: "OrucTakvimi") }
    }
    @Published var ramadanNotifications: RamadanNotificationSettings {
        didSet { state.ramadanNotifications = ramadanNotifications; rescheduleNotifications() }
    }

    /// Sistem, açık ya da koyu. @AppStorage noktalı anahtarda sonraki değişiklikleri ekrana yansıtmadığı için burada tutulur.
    @Published var appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: Appearance.storageKey) ?? "") ?? .system {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: Appearance.storageKey) }
    }
    @Published var themeChoice: ThemeChoice {
        didSet {
            guard themeChoice != oldValue else { return }
            state.theme = themeChoice
            theme = KilitTheme(themeChoice)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
    @Published private(set) var theme: KilitTheme

    private let state = AppConfig.makeState()
    private let selectionStore: SelectionStore
    private let scheduler = LockScheduler()
    let calendar = AppConfig.calendar

    init() {
        selectionStore = SelectionStore(store: state.store)
        // Kilit durumu widget'ı kilitsiz sürümde bunu gösterir.
        state.lockFeatureAvailable = AppConfig.lockFeatureEnabled
        hasCompletedOnboarding = state.hasCompletedOnboarding
        settings = state.settings
        selection = selectionStore.load()
        log = state.log
        location = state.location
        hasChosenLocation = state.hasChosenLocation
        calculation = state.calculation
        notificationSettings = state.notifications
        kaza = state.kaza
        zikir = state.zikir
        goals = state.goals
        ramadan = state.ramadan
        ramadanNotifications = state.ramadanNotifications
        iftarTable = state.iftarTable
        let choice = state.theme
        themeChoice = choice
        theme = KilitTheme(choice)
        refresh()
    }

    /// Kilit ayarlarını ebeveyn mi yönetiyor (aile modunda çocuk telefonu).
    var isManagedByParent: Bool { state.isManagedByParent }

    /// Bu telefon aile modunda çocuk mu.
    var isChildDevice: Bool { state.family?.role == .child }

    /// Depodaki değerleri yeniden okur (aile eşitlemesi ya da veri silme sonrası).
    func reloadFromStore() {
        hasCompletedOnboarding = state.hasCompletedOnboarding
        settings = state.settings
        selection = selectionStore.load()
        iftarTable = state.iftarTable
        location = state.location
        hasChosenLocation = state.hasChosenLocation
        calculation = state.calculation
        notificationSettings = state.notifications
        kaza = state.kaza
        zikir = state.zikir
        goals = state.goals
        ramadan = state.ramadan
        ramadanNotifications = state.ramadanNotifications
        themeChoice = state.theme
        refresh()
    }

    /// "Verilerimi sil": kilitleri ve bildirimleri kaldırır, Ekran Süresi iznini geri alır,
    /// bu telefondaki bütün uygulama verisini (ayarlar, takip, kaza, zikir, indirilen mealler, widget verisi) siler.
    /// İzin geri alınamadıysa `false` döner (çocuk telefonunda Apple ebeveyn onayı isteyebilir).
    func eraseLocalData() async -> Bool {
        var revoked = true
        if AppConfig.lockFeatureEnabled {
            ShieldController().clear()
            scheduler.stopAll()
            if KilitAuthorization.isApproved { revoked = await KilitAuthorization.revoke() }
        }
        notificationTask?.cancel()
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()

        state.eraseAll()
        UserDefaults(suiteName: AppConfig.appGroup)?.removePersistentDomain(forName: AppConfig.appGroup)
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        let fm = FileManager.default
        let directories: [FileManager.SearchPathDirectory] = [.applicationSupportDirectory, .cachesDirectory, .documentDirectory]
        var folders = directories.compactMap { fm.urls(for: $0, in: .userDomainMask).first }
        if let group = fm.containerURL(forSecurityApplicationGroupIdentifier: AppConfig.appGroup) {
            folders.append(group)
        }
        for folder in folders {
            let items = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            // Library/Preferences ayar dosyaları yukarıda silindi; klasörün kendisi sistemindir.
            for item in items where item.lastPathComponent != "Library" { try? fm.removeItem(at: item) }
        }
        WidgetCenter.shared.reloadAllTimelines()
        isAuthorized = false
        reloadFromStore()
        return revoked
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
        return state.calculator.times(for: day, at: location)
    }

    var hijriToday: String { HijriDate(today)?.text ?? "" }

    private var religiousCache: (day: DayKey, days: [ReligiousDay])?

    func religiousDays() -> [ReligiousDay] {
        let day = today
        if let religiousCache, religiousCache.day == day { return religiousCache.days }
        let days = ReligiousCalendar.upcoming(from: day, calendar: calendar)
        religiousCache = (day, days)
        return days
    }

    var tomorrowTimes: DailyPrayerTimes? {
        guard let next = today.adding(days: 1, calendar: calendar) else { return nil }
        return times.first { $0.day == next }
    }

    /// İzni ister; verildiyse `true` döner.
    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            if isChildDevice {
                try await KilitAuthorization.requestForChild()
            } else {
                try await KilitAuthorization.request()
            }
            isAuthorized = KilitAuthorization.isApproved
            reschedule()
            return isAuthorized
        } catch {
            isAuthorized = KilitAuthorization.isApproved
            if isAuthorized { return true }
            errorMessage = L("Ekran Süresi izni verilmedi. Kilit için bu izin gerekiyor; daha sonra Ayarlar'dan tekrar deneyebilirsiniz.")
            return false
        }
    }

    func finishOnboarding() {
        state.hasCompletedOnboarding = true
        hasCompletedOnboarding = true
        reschedule()
        rescheduleNotifications()
    }

    private var notificationTask: Task<Void, Never>?

    /// Bildirim izni yoksa ister (ilk kez), sonra önümüzdeki vakitleri kaydeder.
    func rescheduleNotifications() {
        guard hasCompletedOnboarding else { return }
        let calendar = self.calendar
        let plan = CombinedNotificationPlanner.plan(times: times, prayer: notificationSettings,
                                                     ramadan: ramadanNotifications, now: Date(), calendar: calendar)
        let wantsAny = CombinedNotificationPlanner.wantsAny(prayer: notificationSettings, ramadan: ramadanNotifications)
        // Sırayla çalışsın: eski plan yenisinin üstüne yazmasın.
        let previous = notificationTask
        notificationTask = Task {
            await previous?.value
            if wantsAny { await NotificationScheduler.requestAuthorizationIfNeeded() }
            await NotificationScheduler.schedule(wantsAny ? plan : [], calendar: calendar)
        }
    }

    func setLocation(_ newLocation: PrayerLocation) {
        state.location = newLocation
        location = newLocation
        hasChosenLocation = true
        refresh()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Uygulama her öne geldiğinde çağrılır: vakitleri ve kilit planını tazeler.
    func refresh() {
        times = PrayerTimeUpdater(state: state).update(today: today, calendar: calendar)
        log = state.log
        activeLock = state.activeLock
        isAuthorized = AppConfig.lockFeatureEnabled && KilitAuthorization.isApproved
        streak = StreakCalculator().currentStreak(log: log, enabled: settings.enabledPrayers, today: today, calendar: calendar)
        // Arka planda açıldıysa Ekran Süresi izni henüz okunamayabilir; kilit planını silmemek için
        // bekle. Öne gelince yeniden çağrılır, bildirimleri de `BackgroundRefresh` yeniler.
        if hasCompletedOnboarding, UIApplication.shared.applicationState != .background {
            reschedule()
            rescheduleNotifications()
        }
    }

    func reschedule() {
        guard hasCompletedOnboarding, AppConfig.lockFeatureEnabled else { return }
        guard isLockReady else {
            scheduler.stopAll()
            return
        }
        endLockOutsidePlan()
        do {
            try scheduler.schedule(upcomingLocks(limit: LockPlanner.defaultLimit), calendar: calendar)
        } catch {
            errorMessage = L("Kilitler planlanamadı: \(error.localizedDescription)")
        }
    }

    /// Süre kısaltılınca o anda süren kilit artık planda olmayabilir; beklemeden kaldır.
    private func endLockOutsidePlan() {
        guard !times.isEmpty, let lock = state.activeLock,
              state.activeWindow(times: times, now: Date())?.activityName != lock.activityName else { return }
        ShieldController().clear()
        state.activeLock = nil
        activeLock = nil
    }

    func upcomingLocks(limit: Int = 1) -> [LockWindow] {
        state.plannedWindows(times: times, now: Date(), limit: limit)
    }

    func toggleCompleted(_ prayer: Prayer) {
        var current = state.log
        if current.isCompleted(prayer, on: today) {
            current.unmark(prayer, on: today)
        } else {
            current.markCompleted(prayer, on: today)
            // İftar sofrası kilidi namazla açılmaz; sofra vakti bitince kalkar.
            if let lock = state.activeLock, lock.prayer == prayer, lock.kind == .prayer {
                if AppConfig.lockFeatureEnabled { ShieldController().clear() }
                state.activeLock = nil
            }
        }
        state.log = current
        refresh()
    }

    func pause(hours: Int) {
        // Aile modunda çocuk telefonunda duraklatmayı ebeveyn yapar.
        guard !isManagedByParent else { return }
        settings.pausedUntil = Date().addingTimeInterval(TimeInterval(hours * 3600))
        if AppConfig.lockFeatureEnabled { ShieldController().clear() }
        state.activeLock = nil
        activeLock = nil
    }

    func resume() {
        guard !isManagedByParent else { return }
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
    // MARK: Ramazan

    /// Bu yılın (ya da sıradaki) Ramazan günleri.
    var ramadanDays: [DayKey] {
        let day = today
        if let ramadanCache, ramadanCache.day == day { return ramadanCache.days }
        let days = RamadanCalendar.days(around: day, calendar: calendar)
        ramadanCache = (day, days)
        return days
    }
    private var ramadanCache: (day: DayKey, days: [DayKey])?

    /// Ramazan günlerinin vakitleri (önbellekte yoksa anında hesaplanır).
    func ramadanTimes() -> [DailyPrayerTimes] {
        let cached = Dictionary(uniqueKeysWithValues: times.map { ($0.day, $0) })
        let calc = state.calculator
        return ramadanDays.compactMap { cached[$0] ?? calc.times(for: $0, at: location) }
    }

    func moveMissedFastsToKaza() -> Int {
        var log = ramadan
        var k = kaza
        let n = log.moveMissed(in: ramadanDays, to: &k)
        ramadan = log
        kaza = k
        return n
    }

}

struct DayProgress: Hashable {
    let day: DayKey
    let done: Int
    let total: Int
}
