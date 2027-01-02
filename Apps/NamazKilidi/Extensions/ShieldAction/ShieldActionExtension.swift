import Foundation
import ManagedSettings
import KilitCore
import KilitBlocking

/// Kilit ekranındaki düğmeler.
/// "Kıldım": vakti kılındı olarak işaretler ve kilidi açar.
/// Vakit henüz girmediyse yalnızca uygulamayı kapatır; kılındı saymaz, kilit sürer.
/// "Acil durum": önce kısa bir bekleme başlatır; süre dolunca aynı düğme ("Kilidi aç") günlük haktan
/// düşerek kilidi açar. `.defer` kilit ekranını yeni metinle yeniden çizdirir.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(to: action))
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(to: action))
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(to: action))
    }

    private func respond(to action: ShieldAction) -> ShieldActionResponse {
        let state = AppConfig.makeState()
        switch action {
        case .primaryButtonPressed:
            if let lock = state.activeLock {
                // İftar sofrası kilidi "Tamam" ile yalnızca kapanır; sofra vakti bitince kalkar.
                guard lock.kind == .prayer else { return .close }
                guard state.hasPrayerStarted(lock, now: Date()) else { return .close }
                state.markCompleted(lock.prayer, on: lock.day)
            }
            state.activeLock = nil
            ShieldController().clear()
            return .close
        case .secondaryButtonPressed:
            guard state.pressEmergency(now: Date(), calendar: AppConfig.calendar) else { return .defer }
            ShieldController().clear()
            return .close
        default:
            // Alt menü düğmeleri gibi yeni eylemler şimdilik kullanılmıyor.
            return .none
        }
    }
}
