import DeviceActivity
import Foundation
import KilitCore
import KilitBlocking

/// Ekran Süresi izleyicisi: vakit penceresi başlayınca kilitler, bitince açar.
/// Uygulama kapalıyken de sistem tarafından çalıştırılır. Bellek sınırı düşüktür; ağır iş yapılmaz.
final class MonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard let parsed = LockWindow.parseWithKind(activityName: activity.rawValue) else { return }

        let state = AppConfig.makeState()
        if state.settings.isPaused(at: Date()) { return }
        // İftar sofrası kilidi namaz kılınmış olsa da sürer: amaç sofrada birlikte olmak.
        if parsed.kind == .prayer, state.log.isCompleted(parsed.prayer, on: parsed.day) { return }
        // Plan tazelenince süren pencere yeniden başlar; acil açılan kilidi geri getirme.
        if state.emergencyUnlockedActivity == activity.rawValue { return }

        state.activeLock = ActiveLock(prayer: parsed.prayer, day: parsed.day, activityName: activity.rawValue,
                                      kind: parsed.kind)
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
        let current = state.activeWindow(times: times, now: Date())
        return current?.activityName == active.activityName
    }

    /// Uygulama uzun süre açılmasa da kilitler sürsün: vakitleri tazeler ve
    /// önümüzdeki pencereleri yeniden kaydeder. Hesap hafiftir, internet gerekmez.
    private func planAhead(state: KilitState) {
        LockScheduler.planAhead(state: state, calendar: AppConfig.calendar)
    }
}
