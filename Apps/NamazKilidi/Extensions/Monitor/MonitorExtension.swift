import DeviceActivity
import Foundation
import KilitCore
import KilitBlocking

/// Ekran Süresi izleyicisi: vakit penceresi başlayınca kilitler, bitince açar.
/// Uygulama kapalıyken de sistem tarafından çalıştırılır. Bellek sınırı düşüktür; ağır iş yapılmaz.
final class MonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard let parsed = LockWindow.parse(activityName: activity.rawValue) else { return }

        let state = AppConfig.makeState()
        if state.settings.isPaused(at: Date()) { return }
        if state.log.isCompleted(parsed.prayer, on: parsed.day) { return }
        // Plan tazelenince süren pencere yeniden başlar; acil açılan kilidi geri getirme.
        if state.emergencyUnlockedActivity == activity.rawValue { return }

        state.activeLock = ActiveLock(prayer: parsed.prayer, day: parsed.day, activityName: activity.rawValue)
        ShieldController().shield(SelectionStore(store: state.store).load())
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity.rawValue.hasPrefix("kilit.") else { return }

        let state = AppConfig.makeState()
        // Sonraki vaktin kilidi bu bittiği anda başlamış olabilir; onu açma.
        if !isAnotherLockRunning(besides: activity.rawValue, state: state) {
            state.activeLock = nil
            ShieldController().clear()
        }
        planAhead(state: state)
    }

    private func isAnotherLockRunning(besides name: String, state: KilitState) -> Bool {
        guard let active = state.activeLock, active.activityName != name else { return false }
        let times = PrayerTimeCache(store: state.store).all()
        let current = LockPlanner().activeWindow(from: times, settings: state.settings, now: Date())
        return current?.activityName == active.activityName
    }

    /// Uygulama uzun süre açılmasa da kilitler sürsün: vakitleri tazeler ve
    /// önümüzdeki pencereleri yeniden kaydeder. Hesap hafiftir, internet gerekmez.
    private func planAhead(state: KilitState) {
        guard state.hasCompletedOnboarding else { return }
        let calendar = AppConfig.calendar
        let now = Date()
        let times = PrayerTimeUpdater(state: state).update(today: DayKey(now, calendar: calendar), calendar: calendar)
        let windows = LockPlanner().windows(from: times, settings: state.settings, now: now)
        try? LockScheduler().schedule(windows, calendar: calendar)
    }
}
