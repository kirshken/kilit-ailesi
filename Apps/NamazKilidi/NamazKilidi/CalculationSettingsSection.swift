import SwiftUI
import KilitCore

/// Ayarlar: vakit hesap yöntemi. Varsayılan ülkenin yaygın yöntemi; her yöntem seçilebilir.
struct CalculationSettingsSection: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let loc = model.location
        Section {
            Toggle("Ülkeye göre otomatik", isOn: $model.calculation.automatic)
            Picker("Yöntem", selection: Binding(
                get: { model.calculation.effectiveMethod(for: loc) },
                set: { model.calculation.method = $0; model.calculation.automatic = false }
            )) {
                ForEach(CalculationMethod.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("İkindi", selection: Binding(
                get: { model.calculation.effectiveAsr(for: loc) },
                set: { model.calculation.asr = $0; model.calculation.automatic = false }
            )) {
                // Türkiye'de Diyanet ikindiyi bu yöntemle (asr-ı evvel) hesaplar.
                Text(model.calculation.effectiveMethod(for: loc) == .diyanet
                     ? "Standart (Şafii, Mâlikî, Hanbelî) · Diyanet standardı"
                     : "Standart (Şafii, Mâlikî, Hanbelî)").tag(AsrMethod.standard)
                Text("Hanefi").tag(AsrMethod.hanafi)
            }
            Picker("Yüksek enlem", selection: $model.calculation.highLatitude) {
                Text("Otomatik").tag(HighLatitudeRule?.none)
                Text("Kapalı").tag(HighLatitudeRule?.some(.none))
                Text("Gecenin yarısı").tag(HighLatitudeRule?.some(.middleOfNight))
                Text("Gecenin yedide biri").tag(HighLatitudeRule?.some(.seventhOfNight))
                Text("Açıya göre").tag(HighLatitudeRule?.some(.angleBased))
            }
            DisclosureGroup("Dakika ayarı") {
                stepper("İmsak", \.imsak)
                stepper("Güneş", \.gunes)
                stepper("Öğle", \.ogle)
                stepper("İkindi", \.ikindi)
                stepper("Akşam", \.aksam)
                stepper("Yatsı", \.yatsi)
                if !model.calculation.adjustments.isZero {
                    Button("Ayarları sıfırla") { model.calculation.adjustments = PrayerAdjustments() }
                }
            }
        } header: {
            Text("Vakit hesabı")
        } footer: {
            Text("Otomatikte bulunduğunuz ülkenin yaygın yöntemi kullanılır. Türkiye'de Diyanet'in yöntemi; Diyanet'in yayınladığı vakitlerle en fazla 1 dakika fark olabilir.")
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
                Text(value == 0 ? "0 dk" : String(format: "%+d dk", value))
                    .monospacedDigit()
                    .foregroundStyle(value == 0 ? .secondary : .primary)
            }
        }
    }
}
