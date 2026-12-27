import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

/// Ana ekran: sonraki vakit, bugünün vakitleri, seri. En fazla 3 sekme kuralı için
/// şimdilik tek ekran + ayarlar sayfası.
struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.m) {
                    nextPrayerCard
                    todayCard
                    streakCard
                    if model.settings.pausedUntil != nil && model.settings.isPaused(at: Date()) {
                        pausedCard
                    }
                }
                .padding(Spacing.m)
            }
            .navigationTitle("Namaz Kilidi")
            .toolbar {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                }
            }
        }
    }

    @ViewBuilder private var nextPrayerCard: some View {
        Card {
            if let next = model.nextPrayer {
                Text("Sonraki vakit").font(.subheadline).foregroundStyle(.secondary)
                Text(next.prayer.displayName).font(.largeTitle.bold())
                Text(next.date, style: .relative).font(.title3).foregroundStyle(theme.accent)
            } else {
                Text("Bugünün vakitleri tamamlandı").font(.headline)
            }
        }
    }

    @ViewBuilder private var todayCard: some View {
        Card {
            Text("Bugün").font(.headline)
            if let times = model.todayTimes {
                ForEach(Prayer.allCases, id: \.self) { prayer in
                    let day = times.day
                    let done = model.log.isCompleted(prayer, on: day)
                    Button {
                        model.toggleCompleted(prayer)
                    } label: {
                        HStack {
                            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(done ? theme.accent : .secondary)
                            Text(prayer.displayName)
                            Spacer()
                            Text(times.start(of: prayer), style: .time).foregroundStyle(.secondary)
                        }
                        .font(.body)
                        .frame(minHeight: 36)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text("Vakitler yükleniyor…").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var streakCard: some View {
        Card {
            Text("Seri").font(.headline)
            Text("\(model.streak) gün").font(.title2.bold())
            Text("Haftada bir kaçırılan vakit seriyi bozmaz.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var pausedCard: some View {
        Card {
            Text("Kilitler duraklatıldı").font(.headline)
            SecondaryButton("Şimdi devam et") { model.resume() }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showPicker = false

    var body: some View {
        Form {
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
            Section("Kilit süresi") {
                Stepper("En fazla \(model.settings.maxLockMinutes) dakika",
                        value: $model.settings.maxLockMinutes, in: 15...120, step: 5)
                Stepper("Vakitten \(model.settings.delayMinutes) dakika sonra başla",
                        value: $model.settings.delayMinutes, in: 0...30, step: 5)
                Toggle("Katı mod (günde 1 acil açma)", isOn: $model.settings.strictMode)
            }
            Section("Uygulamalar") {
                Button("Kilitlenecek uygulamaları seç") { showPicker = true }
            }
            Section {
                Button("24 saat duraklat (özel hal, yolculuk, hastalık)") { model.pause(hours: 24) }
                Button("3 gün duraklat") { model.pause(hours: 72) }
            } footer: {
                Text("Vakit verileri şu an deneme verisidir; Diyanet bağlantısı yapılınca gerçek vakitler gelecek.")
            }
        }
        .navigationTitle("Ayarlar")
        .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
    }
}
