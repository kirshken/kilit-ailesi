import KilitCore
import SwiftUI
import KilitDesign

/// Ayarlar: meal seçimi. Uygulama yalnızca Arapça metinle gelir; mealler istenince iner.
/// İndirilebilir meal yoksa bölüm hiç gösterilmez (liste Ayarlar açılınca yenilenir).
struct MealSettingsSection: View {
    @EnvironmentObject private var quran: QuranStore

    var body: some View {
        if !quran.catalog.isEmpty { section }
    }

    private var section: some View {
        Section {
            row(title: L("Yalnızca Arapça"), id: nil, installed: true)
            ForEach(quran.catalog) { pack in
                row(title: pack.name, id: pack.id, installed: quran.installed.contains(pack.id), pack: pack)
            }
        } header: {
            Text(L("Meal"))
        } footer: {
            if let error = quran.mealError { Text(error).foregroundStyle(.red) }
        }
    }

    private func row(title: String, id: String?, installed: Bool, pack: QuranStore.MealPack? = nil) -> some View {
        let selected = quran.selectedMeal == id
        return HStack {
            VStack(alignment: .leading, spacing: Spacing.lines(2)) {
                Text(title)
                if let pack {
                    Text([AppLanguage.locale.localizedString(forLanguageCode: pack.language), pack.note]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                    Text(pack.credit).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if quran.mealBusy == id, id != nil {
                ProgressView()
            } else if let pack, quran.hasUpdate(pack) {
                Button(L("Güncelle")) { Task { await quran.install(pack) } }.buttonStyle(.borderless)
            } else if installed {
                if selected { Image(systemName: "checkmark").foregroundStyle(.tint) }
            } else if let pack {
                Button {
                    Task { await quran.install(pack) }
                } label: {
                    Label(pack.bytes.map { L("İndir (\(ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file)))") } ?? L("İndir"),
                          systemImage: "arrow.down.circle")
                }
                .buttonStyle(.borderless)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if installed { quran.selectMeal(id) } }
        .swipeActions {
            if let id, installed {
                Button(L("Sil"), role: .destructive) { quran.removeMeal(id) }
            }
        }
    }
}
