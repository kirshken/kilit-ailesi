import ManagedSettings
import ManagedSettingsUI
import UIKit
import KilitCore

/// Kilitli uygulama açılınca görünen ekran. Dil teşvik eder, asla utandırmaz.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        makeConfiguration()
    }

    private func makeConfiguration() -> ShieldConfiguration {
        let state = AppConfig.makeState()
        let prayerName = state.activeLock?.prayer.displayName ?? L("Namaz")
        let isEarly = state.activeLock.map { !state.hasPrayerStarted($0, now: Date()) } ?? false
        let palette = state.theme.palette
        let accent = UIColor { traits in
            let c = palette.shades(dark: traits.userInterfaceStyle == .dark).accent
            return UIColor(red: c.red, green: c.green, blue: c.blue, alpha: 1)
        }
        let isIftar = state.activeLock?.kind == .iftarTable
        var title = isIftar ? L("İftar sofrası") : (isEarly ? L("\(prayerName) vakti yaklaşıyor") : L("\(prayerName) vakti"))
        var subtitle = isIftar ? L("Ailenizle sofradasınız. Sofra vakti bitince uygulamalarınız açılacak.")
                               : L("Namazdan sonra uygulamalarınız açılacak.")
        var emergency: String? = L("Acil durum")
        let now = Date()
        let remaining = state.emergencyRemaining(now: now, calendar: AppConfig.calendar)
        switch state.emergencyStage(now: now, calendar: AppConfig.calendar) {
        case .idle:
            break
        case .waiting(let seconds):
            // Ekran kendiliğinden saymaz; düğmeye her basışta kalan süre güncellenir.
            title = L("Bir nefes alın")
            subtitle = L("Gerçekten gerekiyorsa \(seconds) saniye bekleyip “Kilidi aç”a dokunun. Bugün kalan hakkınız: \(remaining).")
            emergency = L("Kilidi aç")
        case .ready:
            subtitle = L("“Kilidi aç”a dokunabilirsiniz. Bugün kalan hakkınız: \(remaining).")
            emergency = L("Kilidi aç")
        case .exhausted:
            subtitle += L(" Bugünkü acil açma hakkınız bitti.")
            emergency = nil
        }
        return ShieldConfiguration(
            backgroundBlurStyle: .systemMaterial,
            backgroundColor: .systemBackground,
            icon: UIImage(systemName: isIftar ? "fork.knife" : "moon.stars.fill"),
            title: ShieldConfiguration.Label(text: title, color: .label),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: .secondaryLabel),
            primaryButtonLabel: ShieldConfiguration.Label(text: (isEarly || isIftar) ? L("Tamam") : L("Kıldım"), color: .systemBackground),
            primaryButtonBackgroundColor: accent,
            secondaryButtonLabel: emergency.map { ShieldConfiguration.Label(text: $0, color: accent) }
        )
    }
}
