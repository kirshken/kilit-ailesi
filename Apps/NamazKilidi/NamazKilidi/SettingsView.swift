import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showPicker = false
    @State private var showLocations = false
    @State private var showLockSetup = false
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    var body: some View {
        Form {
            Section("Konum") {
                Button {
                    showLocations = true
                } label: {
                    HStack {
                        Label(model.location.name, systemImage: "mappin.circle.fill")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("Değiştir").foregroundStyle(.secondary)
                    }
                }
            }

            NotificationSettingsSection()

            Section("Görünüm") {
                Picker("Tema", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
            }

            Section {
                if model.isAuthorized {
                    Label("Ekran Süresi izni verildi", systemImage: "checkmark.shield.fill")
                    Button(model.hasSelection ? "Kilitlenecek uygulamaları değiştir" : "Kilitlenecek uygulamaları seç") {
                        showPicker = true
                    }
                } else {
                    Button {
                        showLockSetup = true
                    } label: {
                        Label("Kilidi kur", systemImage: "lock.fill")
                    }
                }
            } header: {
                Text("Kilit")
            } footer: {
                if !model.isAuthorized {
                    Text("Vakitler kilit olmadan da çalışır. Kilit için Apple'ın Ekran Süresi izni gerekir; önce ne yapacağımızı kısaca anlatıyoruz.")
                }
            }

            Section("Kilitlenecek vakitler") {
                ForEach(Prayer.allCases, id: \.self) { prayer in
                    Toggle(prayer.displayName, isOn: Binding(
                        get: { model.settings.enabledPrayers.contains(prayer) },
                        set: { on in
                            if on { model.settings.enabledPrayers.insert(prayer) }
                            else { model.settings.enabledPrayers.remove(prayer) }
                        }
                    ))
                }
            }

            Section {
                LockTimingPicker(delayMinutes: $model.settings.delayMinutes,
                                 maxLockMinutes: $model.settings.maxLockMinutes)
                Toggle("Katı mod (günde 1 acil açma)", isOn: $model.settings.strictMode)
            } header: {
                Text("Kilit zamanı")
            }

            Section {
                Button("24 saat duraklat (özel hal, yolculuk, hastalık)") { model.pause(hours: 24) }
                Button("3 gün duraklat") { model.pause(hours: 72) }
            } footer: {
                Text("Vakitler Diyanet'in hesap yöntemiyle telefonda hesaplanır; internet gerekmez. Diyanet'in yayınladığı vakitlerle en fazla 1 dakika fark olabilir.")
            }
        }
        .navigationTitle("Ayarlar")
        .scrollContentBackground(.hidden)
        .background(KilitTheme.sandBackground.ignoresSafeArea())
        .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
        .sheet(isPresented: $showLocations) { LocationPickerView() }
        .sheet(isPresented: $showLockSetup) { LockSetupView() }
    }
}

/// Saat uygulamasındaki gibi kaydırmalı iki tekerlek ve üstünde kilidin ne zaman
/// başlayıp bittiğini gösteren küçük bir zaman çizgisi.
struct LockTimingPicker: View {
    @Binding var delayMinutes: Int
    @Binding var maxLockMinutes: Int
    @Environment(\.kilitTheme) private var theme

    private let delayOptions = Array(stride(from: 0, through: 30, by: 5))
    private let durationOptions = Array(stride(from: 15, through: 120, by: 5))

    var body: some View {
        VStack(spacing: Spacing.m) {
            timeline

            HStack(spacing: 0) {
                wheel(title: "Başlangıç", selection: $delayMinutes, options: delayOptions) { m in
                    m == 0 ? "Hemen" : "\(m) dk sonra"
                }
                Divider().frame(height: 120)
                wheel(title: "Süre", selection: $maxLockMinutes, options: durationOptions) { m in
                    "\(m) dk"
                }
            }
        }
        .padding(.vertical, Spacing.xs)
    }

    private var timeline: some View {
        let total = Double(delayMinutes + maxLockMinutes)
        let delayRatio = total == 0 ? 0 : Double(delayMinutes) / total
        return VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill))
                    Capsule()
                        .fill(theme.accent)
                        .frame(width: max(8, w * (1 - delayRatio)))
                        .offset(x: w * delayRatio)
                    Image(systemName: "lock.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .offset(x: w * delayRatio + 8)
                }
            }
            .frame(height: 22)
            HStack {
                Text("Vakit girer")
                Spacer()
                Text("Kilit \(maxLockMinutes) dk sürer")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .animation(.easeInOut(duration: 0.2), value: delayMinutes)
        .animation(.easeInOut(duration: 0.2), value: maxLockMinutes)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(delayMinutes == 0
            ? "Kilit vakit girince başlar, \(maxLockMinutes) dakika sürer"
            : "Kilit vakitten \(delayMinutes) dakika sonra başlar, \(maxLockMinutes) dakika sürer")
    }

    private func wheel(title: String, selection: Binding<Int>, options: [Int], label: @escaping (Int) -> String) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Picker(title, selection: selection) {
                ForEach(options, id: \.self) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(height: 120)
            .clipped()
        }
        .frame(maxWidth: .infinity)
    }
}
