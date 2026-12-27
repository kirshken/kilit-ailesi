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

        state.activeLock = ActiveLock(prayer: parsed.prayer, day: parsed.day, activityName: activity.rawValue)
        ShieldController().shield(SelectionStore(store: state.store).load())
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity.rawValue.hasPrefix("kilit.") else { return }

        let state = AppConfig.makeState()
        if state.activeLock?.activityName == activity.rawValue {
            state.activeLock = nil
        }
        ShieldController().clear()
    }
}
