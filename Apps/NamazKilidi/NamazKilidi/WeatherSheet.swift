import KilitCore
import SwiftUI
import KilitDesign

/// Hava ayrıntısı ve Apple'ın istediği kaynak gösterimi.
struct WeatherSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var weather: WeatherModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                if let w = weather.current {
                    Image(systemName: w.symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 56))
                    Text("\(w.temperature)°")
                        .font(.system(size: 56, weight: .light, design: .rounded))
                    Text(w.condition).font(.title3)
                    Text(L("Hissedilen \(w.feelsLike)°")).foregroundStyle(.secondary)
                    Text(model.location.name).font(.footnote).foregroundStyle(.secondary)
                } else {
                    Image(systemName: "icloud.slash").font(.system(size: 48)).foregroundStyle(.secondary)
                    Text(L("Hava durumu alınamadı")).font(.title3)
                    Text(L("Apple'ın hava durumu servisi şu an yanıt vermiyor."))
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    SecondaryButton(L("Tekrar dene")) { Task { await weather.refresh(for: model.location) } }
                }
                Spacer()
                VStack(spacing: Spacing.s) {
                    if let url = scheme == .dark ? weather.attributionLogoDark : weather.attributionLogoLight {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            EmptyView()
                        }
                        .frame(height: 14)
                    }
                    if let legal = weather.attributionLegal {
                        Link(L("Hava durumu veri kaynakları"), destination: legal).font(.footnote)
                    }
                }
            }
            .padding(Spacing.l)
            .navigationTitle(L("Hava durumu"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(L("Bitti")) { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Ayarlar'daki vakit bildirimleri bölümü: her vakit için süre seçimi ve ezan.
struct NotificationSettingsSection: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @State private var expanded: NotifyRowID?

    struct NotifyRowID: Hashable { let raw: String }

    var body: some View {
        Section {
            ForEach(KilitCoreSlots.all, id: \.rawValue) { slot in
                let pref = model.notificationSettings[slot]
                let isOpen = expanded?.raw == slot.rawValue
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Button {
                        withAnimation { expanded = isOpen ? nil : NotifyRowID(raw: slot.rawValue) }
                    } label: {
                        HStack(spacing: Spacing.m) {
                            Image(systemName: KilitCoreSlots.symbol(slot))
                                .foregroundStyle(theme.accent)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(slot.title).foregroundStyle(.primary)
                                Text(subtitle(pref)).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(isOpen ? 180 : 0))
                        }
                    }
                    .buttonStyle(.plain)

                    if isOpen {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Spacing.s) {
                                ForEach(Array(NotificationPreferenceChoices.all.enumerated()), id: \.offset) { _, choice in
                                    let selected = pref.minutesBefore == choice
                                    Button {
                                        model.notificationSettings[slot].minutesBefore = choice
                                    } label: {
                                        Text(NotificationPreferenceChoices.label(choice))
                                            .font(.subheadline)
                                            .padding(.horizontal, 14).padding(.vertical, 8)
                                            .background(selected ? theme.accent : Color.clear, in: Capsule())
                                            .foregroundStyle(selected ? theme.card : .primary)
                                            .overlay(Capsule().stroke(theme.track, lineWidth: selected ? 0 : 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if slot != .gunes {
                            Toggle(L("Vaktinde ezan sesi"), isOn: Binding(
                                get: { model.notificationSettings[slot].ezan },
                                set: { model.notificationSettings[slot].ezan = $0 }
                            ))
                            .disabled(pref.minutesBefore != 0)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text(L("Vakit bildirimleri"))
        } footer: {
            Text(NotificationScheduler.hasEzanSound
                 ? L("Ezan sesi yalnızca vaktinde gelen bildirimde çalar.")
                 : L("Ezan sesi dosyası henüz eklenmedi; şimdilik bildirimlerde telefonun kendi sesi çalar."))
        }
    }

    private func subtitle(_ pref: KilitCoreNotificationPreference) -> String {
        var text = NotificationPreferenceChoices.label(pref.minutesBefore)
        if pref.ezan && pref.minutesBefore == 0 { text += L(" · Ezan açık") }
        return text
    }
}
