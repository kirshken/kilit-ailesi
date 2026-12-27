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
        let prayerName = state.activeLock?.prayer.displayName ?? "Namaz"
        let accent = UIColor(red: 0.13, green: 0.52, blue: 0.40, alpha: 1)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemMaterial,
            backgroundColor: .systemBackground,
            icon: UIImage(systemName: "moon.stars.fill"),
            title: ShieldConfiguration.Label(text: "\(prayerName) vakti", color: .label),
            subtitle: ShieldConfiguration.Label(text: "Namazdan sonra uygulamalarınız açılacak.", color: .secondaryLabel),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Kıldım", color: .white),
            primaryButtonBackgroundColor: accent,
            secondaryButtonLabel: ShieldConfiguration.Label(text: "Acil durum", color: accent)
        )
    }
}
