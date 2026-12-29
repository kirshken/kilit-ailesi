import SwiftUI
import KilitCore
import KilitDesign

/// Kur'an sekmesi: sure listesi; ilk açılışta metin ve meal indirilir.
struct QuranView: View {
    @EnvironmentObject private var quran: QuranStore
    @Environment(\.kilitTheme) private var theme
    @State private var query = ""

    private var filtered: [Int] {
        let all = Array(1...114)
        guard !query.isEmpty else { return all }
        let tr = Locale(identifier: "tr_TR")
        return all.filter {
            Surahs.names[$0 - 1].range(of: query, options: [.caseInsensitive, .diacriticInsensitive], locale: tr) != nil
                || String($0) == query
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if quran.state != .ready {
                    Section { downloadCard.listRowBackground(theme.card) }
                }
                Section {
                    NavigationLink {
                        List { MealSettingsSection() }
                            .scrollContentBackground(.hidden)
                            .background(theme.background.ignoresSafeArea())
                            .navigationTitle(L("Meal"))
                            .navigationBarTitleDisplayMode(.inline)
                            .task { await quran.refreshCatalog() }
                    } label: {
                        HStack {
                            Label(L("Meal"), systemImage: "character.book.closed")
                            Spacer()
                            Text(quran.selectedPack?.name ?? L("Yalnızca Arapça"))
                                .foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .listRowBackground(theme.card)
                }
                Section {
                    ForEach(filtered, id: \.self) { n in
                        NavigationLink(value: n) {
                            HStack(spacing: Spacing.m) {
                                Text("\(n)")
                                    .font(.footnote.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(theme.accent)
                                    .frame(width: 34, height: 34)
                                    .background(theme.accentSoft, in: RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(Surahs.names[n - 1]).font(.body.weight(.medium))
                                    Text(L("\(Surahs.ayahCounts[n - 1]) ayet")).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(quran.state != .ready)
                        .listRowBackground(theme.card)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if let pack = quran.selectedPack { MealCredit(pack: pack) }
                        Link("Arapça metin: Tanzil Projesi (tanzil.net)", destination: URL(string: "https://tanzil.net")!)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.background.ignoresSafeArea())
            .searchable(text: $query, prompt: L("Sure ara"))
            .navigationTitle(L("Kur'an-ı Kerîm"))
            .navigationDestination(for: Int.self) { SurahView(surah: $0) }
        }
    }

    @ViewBuilder private var downloadCard: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Label(L("Kur'an metni bir kez indirilir"), systemImage: "arrow.down.circle")
                .font(.headline)
            Text(L("Yaklaşık 4 MB. Sonra internetsiz okunur."))
                .font(.footnote).foregroundStyle(.secondary)
            switch quran.state {
            case .downloading:
                HStack { ProgressView(); Text(L("İndiriliyor…")).foregroundStyle(.secondary) }
            case .failed(let message):
                Text(message).font(.footnote).foregroundStyle(.red)
                Button(L("Tekrar dene")) { Task { await quran.download() } }
            default:
                Button(L("İndir")) { Task { await quran.download() } }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(theme.card)
            }
        }
        .padding(.vertical, Spacing.xs)
    }
}

/// Bir sure: Arapça ayetler; ayete dokununca meali açılır.
struct SurahView: View {
    let surah: Int
    @EnvironmentObject private var quran: QuranStore
    @Environment(\.kilitTheme) private var theme
    @AppStorage("kilit.kuran.fontSize") private var fontSize = 26.0
    @AppStorage("kilit.kuran.showAllMeal") private var showAllMeal = false
    @State private var open: Set<Int> = []
    @State private var showFont = false

    var body: some View {
        List {
            ForEach(Array(quran.ayahs(of: surah)), id: \.number) { ayah in
                VStack(alignment: .trailing, spacing: Spacing.s) {
                    HStack(alignment: .top) {
                        Text("\(ayah.number)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .frame(width: 28, height: 28)
                            .background(Circle().stroke(theme.accent.opacity(0.5)))
                        Spacer(minLength: Spacing.s)
                        Text(ayah.arabic)
                            .font(.system(size: fontSize))
                            .multilineTextAlignment(.trailing)
                            .environment(\.layoutDirection, .rightToLeft)
                            .lineSpacing(fontSize * 0.35)
                    }
                    if (showAllMeal || open.contains(ayah.number)), let meal = ayah.meal {
                        VStack(alignment: .leading, spacing: Spacing.s) {
                            Text(meal).font(.subheadline)
                            if let note = quran.note(for: ayah) {
                                Text(note).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Spacing.s + 4)
                            .background(theme.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                            .environment(\.layoutDirection, quran.selectedPack?.isRightToLeft == true ? .rightToLeft : .leftToRight)
                    }
                }
                .padding(.vertical, Spacing.xs)
                .contentShape(Rectangle())
                .onTapGesture {
                    if open.contains(ayah.number) { open.remove(ayah.number) } else { open.insert(ayah.number) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityHint(ayah.meal == nil ? "" : L("Meali göstermek için dokunun"))
                .listRowBackground(Color.clear)
            }
            if let pack = quran.selectedPack {
                MealCredit(pack: pack)
                    .font(.caption).foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(theme.background.ignoresSafeArea())
        .navigationTitle(Surahs.names[surah - 1])
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if quran.ayahs(of: surah).contains(where: { $0.meal != nil }) {
                        Toggle(L("Tüm mealleri göster"), isOn: $showAllMeal)
                    }
                    Button(L("Yazıyı büyüt")) { fontSize = min(44, fontSize + 2) }
                    Button(L("Yazıyı küçült")) { fontSize = max(18, fontSize - 2) }
                } label: {
                    Image(systemName: "textformat.size")
                }
            }
        }
    }
}

/// Mealin künyesi: çevirmen, kaynak ve sürüm (kaynağın yayımlama koşulu).
struct MealCredit: View {
    let pack: QuranStore.MealPack

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L("Meal") + ": " + pack.name)
            Link(pack.credit, destination: URL(string: "https://quranenc.com")!)
        }
    }
}
