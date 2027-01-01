import KilitCore
import SwiftUI
import KilitDesign

/// Hava ayrıntısı ve Apple'ın istediği kaynak gösterimi. Pencere baştan sona gündüz mavisidir.
struct WeatherSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var weather: WeatherModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.lines(4)) {
                if let w = weather.current {
                    HStack(alignment: .center) {
                        Text("\(w.temperature)°")
                            .font(.custom("Schibsted Grotesk", fixedSize: 112).weight(.heavy))
                            .tracking(-3)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        Spacer()
                        Image(systemName: w.symbol).font(.system(size: 64, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    Text(w.condition).font(.sky(26, .heavy, relativeTo: .title))
                    Text(L("Hissedilen \(w.feelsLike)°"))
                    Text(model.location.name)
                } else {
                    Text(L("Hava durumu alınamadı")).font(.sky(30, .heavy, relativeTo: .title))
                    Text(L("Apple'ın hava durumu servisi şu an yanıt vermiyor."))
                    Button { Task { await weather.refresh(for: model.location) } } label: {
                        Text(L("Tekrar dene"))
                            .font(.sky(18, .bold, relativeTo: .headline))
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .overlay(Rectangle().stroke(.white, lineWidth: 2))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 16)
                }
                Spacer(minLength: 16)
                HStack {
                    // Zemin koyu olduğundan her temada açık renkli amblem.
                    if let url = weather.attributionLogoDark {
                        AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { EmptyView() }
                            .frame(height: 14)
                    }
                    Spacer()
                    if let legal = weather.attributionLegal {
                        Link(destination: legal) { Text(L("Hava durumu veri kaynakları")).underline() }
                            .font(.sky(14, relativeTo: .footnote))
                            .frame(minHeight: 44)
                    }
                }
            }
            .font(.sky(18, .semibold))
            .tint(.white)
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Sky.day.ignoresSafeArea())
            .skySheet(L("Hava durumu"), color: Sky.day)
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
                            Rectangle()
                                .fill(slot == .imsak || slot == .yatsi ? Sky.nightMark : slot.color)
                                .frame(width: 8, height: 38)
                            VStack(alignment: .leading, spacing: Spacing.lines(2)) {
                                Text(slot.title).foregroundStyle(.primary)
                                Text(subtitle(pref)).font(.sky(15, relativeTo: .subheadline)).foregroundStyle(.secondary)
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
                                            .font(.sky(16, .bold, relativeTo: .callout))
                                            .padding(.horizontal, 14).frame(minHeight: 44)
                                            .foregroundStyle(selected ? Sky.ink : Color.primary)
                                            .background(selected ? Sky.amber : Color.secondary.opacity(0.14))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if slot != .gunes, NotificationScheduler.hasEzanSound {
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
        } footer: {
            if NotificationScheduler.hasEzanSound {
                Text(L("Ezan sesi yalnızca vaktinde gelen bildirimde çalar."))
            }
        }
    }

    private func subtitle(_ pref: KilitCoreNotificationPreference) -> String {
        var text = NotificationPreferenceChoices.label(pref.minutesBefore)
        if pref.ezan && pref.minutesBefore == 0 && NotificationScheduler.hasEzanSound { text += L(" · Ezan açık") }
        return text
    }
}
