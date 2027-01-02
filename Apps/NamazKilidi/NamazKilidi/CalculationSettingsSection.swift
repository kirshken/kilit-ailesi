import SwiftUI
import KilitCore

/// Ayarlar: vakit hesap yöntemi. Varsayılan ülkenin yaygın yöntemi; her yöntem seçilebilir.
struct CalculationSettingsSection: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let loc = model.location
        Section {
            Toggle(L("Ülkeye göre otomatik"), isOn: $model.calculation.automatic)
            Picker(L("Yöntem"), selection: Binding(
                get: { model.calculation.effectiveMethod(for: loc) },
                set: { model.calculation.method = $0; model.calculation.automatic = false }
            )) {
                ForEach(CalculationMethod.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker(L("İkindi"), selection: Binding(
                get: { model.calculation.effectiveAsr(for: loc) },
                set: { model.calculation.asr = $0; model.calculation.automatic = false }
            )) {
                // Türkiye'de Diyanet ikindiyi bu yöntemle (asr-ı evvel) hesaplar.
                Text(model.calculation.effectiveMethod(for: loc) == .diyanet
                     ? L("Diyanet standardı")
                     : L("Standart (Şafii, Mâlikî, Hanbelî)")).tag(AsrMethod.standard)
                Text(L("Hanefi")).tag(AsrMethod.hanafi)
            }
            Picker(L("Yüksek enlem"), selection: $model.calculation.highLatitude) {
                Text(L("Otomatik")).tag(HighLatitudeRule?.none)
                Text(L("Kapalı")).tag(HighLatitudeRule?.some(.none))
                Text(L("Gecenin yarısı")).tag(HighLatitudeRule?.some(.middleOfNight))
                Text(L("Gecenin yedide biri")).tag(HighLatitudeRule?.some(.seventhOfNight))
                Text(L("Açıya göre")).tag(HighLatitudeRule?.some(.angleBased))
            }
            DisclosureGroup(L("Dakika ayarı")) {
                stepper(L("İmsak"), \.imsak)
                stepper(L("Güneş"), \.gunes)
                stepper(L("Öğle"), \.ogle)
                stepper(L("İkindi"), \.ikindi)
                stepper(L("Akşam"), \.aksam)
                stepper(L("Yatsı"), \.yatsi)
                if !model.calculation.adjustments.isZero {
                    Button(L("Ayarları sıfırla")) { model.calculation.adjustments = PrayerAdjustments() }
                }
            }
        } footer: {
            Text(loc.resolvedCountryCode != "TR"
                 ? L("Otomatikte bulunduğunuz ülkede yaygın olan yöntem kullanılır.")
                 : L("Otomatikte bulunduğunuz ülkenin yaygın yöntemi kullanılır. Türkiye'de Diyanet'in yöntemi; Diyanet'in yayınladığı vakitlerle en fazla 1 dakika fark olabilir."))
        }
    }

    private func stepper(_ title: String, _ key: WritableKeyPath<PrayerAdjustments, Int>) -> some View {
        let value = model.calculation.adjustments[keyPath: key]
        return Stepper(value: Binding(
            get: { model.calculation.adjustments[keyPath: key] },
            set: { model.calculation.adjustments[keyPath: key] = $0 }
        ), in: -30...30) {
            HStack {
                Text(title)
                Spacer()
                Text(value == 0 ? L("0 dk") : String(format: "%+d dk", value))
                    .monospacedDigit()
                    .foregroundStyle(value == 0 ? .secondary : .primary)
            }
        }
    }
}
