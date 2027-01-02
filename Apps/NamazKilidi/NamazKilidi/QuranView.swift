import SwiftUI
import KilitCore
import KilitDesign

/// Kur'an sekmesi: kaldığınız yer, cüz şeridi ve sure listesi.
struct QuranView: View {
    @EnvironmentObject private var quran: QuranStore
    @Environment(\.kilitTheme) private var theme
    @AppStorage(QuranPlace.storageKey) private var place = -1
    @State private var query = ""
    @State private var picked: Int?

    private struct Meal: Hashable {}
    private var ready: Bool { quran.state == .ready }
    private var current: Int { max(0, place) }
    private var juz: Int { picked ?? Mushaf.juz(of: current) }

    private var filtered: [Int] {
        let all = Array(1...114)
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return all }
        let tr = Locale(identifier: "tr_TR")
        return all.filter {
            Surahs.names[$0 - 1].range(of: text, options: [.caseInsensitive, .diacriticInsensitive], locale: tr) != nil
                || $0 == Int(text)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(L("Kur'an")).font(.sky(22, .heavy, relativeTo: .title2))
                        Spacer()
                        NavigationLink(value: Meal()) {
                            Text(L("Meal")).font(.sky(17, .bold)).underline().frame(minHeight: 44)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 4)
                    if ready { placeHeader } else { downloadHeader }
                    search
                    results
                    credits
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .overlay(alignment: .top) { Sky.paper.ignoresSafeArea(edges: .top).frame(height: 0) }
            .safeAreaInset(edge: .bottom, spacing: 0) { RecitationBar() }
            .buttonStyle(.plain)
            .background(Sky.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Int.self) { ReadingView(start: $0) }
            .navigationDestination(for: Meal.self) { _ in
                List { MealSettingsSection() }
                    .scrollContentBackground(.hidden)
                    .background(theme.background.ignoresSafeArea())
                    .navigationTitle(L("Meal"))
                    .navigationBarTitleDisplayMode(.inline)
                    .task { await quran.refreshCatalog() }
            }
        }
    }

    // MARK: Kaldığınız yer

    private var placeHeader: some View {
        let spot = Mushaf.location(of: current)
        return VStack(alignment: .leading, spacing: Spacing.lines(4)) {
            Text(place < 0 ? L("Okumaya başlayın") : L("Kaldığınız yer")).font(.sky(17))
            Text("\(Surahs.names[spot.surah - 1]) \(spot.number)")
                .font(.sky(54, .heavy, relativeTo: .largeTitle))
                .tracking(-1.5)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            Text(L("\(Mushaf.juz(of: current)). cüz, sayfa \(Mushaf.page(of: current))")).font(.sky(17))
            NavigationLink(value: current) {
                HStack {
                    Text(place < 0 ? L("Oku") : L("Okumaya devam et")).font(.sky(19, .bold, relativeTo: .headline))
                    Spacer()
                    Image(systemName: "arrow.forward").font(.headline.weight(.bold))
                }
                .padding(.horizontal, 18)
                .frame(minHeight: 56)
                .background(.white)
                .foregroundStyle(Sky.night)
            }
            .padding(.top, Spacing.m)
            juzStrip.padding(.top, Spacing.m)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sky.night)
    }

    /// 30 cüz: parmağı gezdirince cüz seçilir, altındaki satır oraya götürür.
    private var juzStrip: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            GeometryReader { geo in
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(1...Mushaf.juzCount, id: \.self) { n in
                        Rectangle()
                            .fill(n == juz ? Sky.amber : n < Mushaf.juz(of: current) ? .white : Color(red: 0.36, green: 0.392, blue: 0.659))
                            .frame(height: n == juz ? 60 : 32)
                    }
                }
                .frame(height: 60, alignment: .bottom)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 8).onChanged { pick(at: $0.location.x, width: geo.size.width) })
                .simultaneousGesture(SpatialTapGesture().onEnded { pick(at: $0.location.x, width: geo.size.width) })
            }
            .frame(height: 60)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement()
            .accessibilityLabel(L("Cüz seçimi"))
            .accessibilityValue(L("\(juz). cüz"))
            .accessibilityAdjustableAction { direction in
                picked = min(30, max(1, juz + (direction == .increment ? 1 : -1)))
            }
            NavigationLink(value: Mushaf.start(ofJuz: juz)) {
                HStack {
                    Text(L("\(juz). cüz, sayfa \(Mushaf.page(of: Mushaf.start(ofJuz: juz)))"))
                    Spacer()
                    Text(L("Aç")).underline()
                }
                .font(.sky(17, .bold))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
        }
    }

    private func pick(at x: CGFloat, width: CGFloat) {
        guard width > 0 else { return }
        let n = min(30, max(1, Int(x / width * 30) + 1))
        if n != juz { UISelectionFeedbackGenerator().selectionChanged() }
        picked = n
    }

    // MARK: Liste

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.body.weight(.bold))
            TextField(L("Sure, cüz ya da sayfa"), text: $query)
                .font(.sky(18))
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark").font(.body.weight(.bold)).frame(width: 44, height: 44) }
                    .accessibilityLabel(L("Temizle"))
            }
        }
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(.primary).frame(height: 3) }
        .padding(.horizontal, 22)
        .padding(.top, 14)
    }

    @ViewBuilder private var results: some View {
        if let n = Int(query.trimmingCharacters(in: .whitespaces)) {
            if (1...Mushaf.juzCount).contains(n) {
                row(number: nil, title: L("\(n). cüz"), detail: L("Sayfa \(Mushaf.page(of: Mushaf.start(ofJuz: n)))"), start: Mushaf.start(ofJuz: n))
            }
            if (1...Mushaf.pageCount).contains(n) {
                let first = Mushaf.ayahs(onPage: n).lowerBound
                row(number: nil, title: L("Sayfa \(n)"), detail: Surahs.names[Mushaf.location(of: first).surah - 1], start: first)
            }
        }
        ForEach(filtered, id: \.self) { n in
            let start = Mushaf.start(ofSurah: n)
            row(number: n, title: Surahs.names[n - 1],
                detail: L("\(Surahs.ayahCounts[n - 1]) ayet, sayfa \(Mushaf.page(of: start))"), start: start)
        }
    }

    private func row(number: Int?, title: String, detail: String, start: Int) -> some View {
        NavigationLink(value: start) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if let number {
                    Text("\(number)").font(.sky(15)).monospacedDigit().foregroundStyle(.secondary).frame(width: 32, alignment: .leading)
                }
                Text(title).font(.sky(21, .bold, relativeTo: .title3))
                Spacer(minLength: Spacing.s)
                Text(detail).font(.sky(15, relativeTo: .subheadline)).foregroundStyle(.secondary)
            }
            .frame(minHeight: 55)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
        }
        .disabled(!ready)
        .padding(.horizontal, 22)
    }

    private var credits: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let pack = quran.selectedPack { MealCredit(pack: pack) }
            Link("Arapça metin: Tanzil Projesi (tanzil.net)", destination: URL(string: "https://tanzil.net")!)
            Link(L("Ses: \(RecitationPlayer.reciter) (Wikimedia Commons, CC0)"), destination: URL(string: "https://commons.wikimedia.org/wiki/Category:Recitations_of_the_Qur%27an_by_Aaqib_Azeez")!)
        }
        .font(.sky(14, relativeTo: .footnote))
        .foregroundStyle(.secondary)
        .padding(22)
    }

    private var downloadHeader: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(L("Kur'an metni bir kez indirilir"))
                .font(.sky(34, .heavy, relativeTo: .largeTitle)).tracking(-1)
            Text(L("Yaklaşık 4 MB. Sonra internetsiz okunur.")).font(.sky(17))
            if case .failed(let message) = quran.state { Text(message).font(.sky(16, .bold)) }
            if quran.state == .downloading {
                HStack { ProgressView().tint(.white); Text(L("İndiriliyor…")).font(.sky(17, .bold)) }.frame(minHeight: 56)
            } else {
                Button { Task { await quran.download() } } label: {
                    Text(quran.state == .notDownloaded ? L("İndir") : L("Tekrar dene"))
                        .font(.sky(19, .bold, relativeTo: .headline))
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(.white)
                        .foregroundStyle(Sky.night)
                }
                .padding(.top, Spacing.s)
            }
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sky.night)
    }
}

/// Bir sure: Arapça ayetler; ayete dokununca meali açılır.
struct SurahView: View {
    let surah: Int
    /// Açılışta gösterilecek ayet.
    var start = 1
    @EnvironmentObject private var quran: QuranStore
    @Environment(\.kilitTheme) private var theme
    @AppStorage("kuranYaziBoyu") private var fontSize = 26.0
    @AppStorage("kuranTumMealler") private var showAllMeal = false
    @State private var open: Set<Int> = []

    var body: some View {
        ScrollViewReader { proxy in
            list.onAppear { if start > 1 { proxy.scrollTo(start, anchor: .top) } }
        }
    }

    private var list: some View {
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
                            .font(.mushaf(fontSize))
                            .multilineTextAlignment(.leading)
                            .environment(\.layoutDirection, .rightToLeft)
                            .lineSpacing(fontSize * 0.2)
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
        .background(Sky.paper.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            if quran.selectedPack != nil {
                Toggle(L("Tüm mealleri göster"), isOn: $showAllMeal)
                    .font(.sky(16))
                    .padding(.horizontal, 22).padding(.vertical, Spacing.s)
                    .background(Sky.paper)
            }
        }
    }
}

/// Mealin künyesi: çevirmen, kaynak ve sürüm (kaynağın yayımlama koşulu).
struct MealCredit: View {
    let pack: QuranStore.MealPack

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lines(2)) {
            Text(L("Meal") + ": " + pack.name)
            Link(pack.credit, destination: URL(string: "https://quranenc.com")!)
        }
    }
}
