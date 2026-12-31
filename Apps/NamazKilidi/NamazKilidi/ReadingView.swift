import SwiftUI
import KilitCore
import KilitDesign

/// Mushaf sayfası: ayetler akar; dokunulan ayet işaretlenir, meali altta açılır.
struct ReadingView: View {
    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var model: AppModel
    @AppStorage(QuranPlace.storageKey) private var place = -1
    @AppStorage("kilit.kuran.fontSize") private var fontSize = 26.0
    @AppStorage("kilit.kuran.verseList") private var verseList = false
    @State private var page: Int
    @State private var selected: Int
    @State private var savedNote = false

    init(start: Int) {
        _page = State(initialValue: Mushaf.page(of: start))
        _selected = State(initialValue: start)
    }

    private static let numberColor = KilitTheme.dynamic(light: (0.69, 0.267, 0.416), dark: (0.949, 0.663, 0.231))

    private var surah: Int { Mushaf.location(of: selected).surah }

    var body: some View {
        Group {
            if verseList {
                SurahView(surah: surah, start: Mushaf.location(of: selected).number)
            } else {
                VStack(spacing: 0) {
                    pageText
                    panel
                }
                .background(Sky.paper.ignoresSafeArea())
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { RecitationBar(surah: surah) }
        // Dinleme şeridiyle aynı renk; yazılar iki temada da koyu.
        .toolbarBackground(Sky.amber, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.light, for: .navigationBar)
        .statusBarText(.dark)
        .navigationTitle(verseList ? Surahs.names[surah - 1]
                                   : L("\(Mushaf.juz(of: Mushaf.ayahs(onPage: page).lowerBound)). cüz, sayfa \(page)"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker(L("Gösterim"), selection: $verseList) {
                        Text(L("Sayfa sayfa")).tag(false)
                        Text(L("Ayet ayet")).tag(true)
                    }
                    Button(L("Yazıyı büyüt")) { fontSize = min(44, fontSize + 2) }
                    Button(L("Yazıyı küçült")) { fontSize = max(18, fontSize - 2) }
                } label: {
                    Image(systemName: "textformat.size").foregroundStyle(Sky.ink)
                }
                .accessibilityLabel(L("Gösterim"))
            }
        }
    }

    // MARK: Sayfa

    /// Sayfadaki ayetler, sureye göre öbeklenmiş.
    private var groups: [(surah: Int, ayahs: Range<Int>)] {
        var out: [(surah: Int, ayahs: Range<Int>)] = []
        for i in Mushaf.ayahs(onPage: page) {
            let s = Mushaf.location(of: i).surah
            if let last = out.last, last.surah == s {
                out[out.count - 1].ayahs = last.ayahs.lowerBound..<(i + 1)
            } else {
                out.append((s, i..<(i + 1)))
            }
        }
        return out
    }

    private var pageText: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s) {
                ForEach(groups, id: \.surah) { group in
                    if Mushaf.location(of: group.ayahs.lowerBound).number == 1 {
                        Text(Surahs.names[group.surah - 1])
                            .font(.sky(38, .heavy, relativeTo: .largeTitle))
                            .tracking(-1)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, Spacing.s)
                    }
                    Text(text(of: group.ayahs))
                        .lineSpacing(fontSize * 0.25)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 680)
                        .frame(maxWidth: .infinity)
                        .environment(\.layoutDirection, .rightToLeft)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, Spacing.m)
        }
        .id(page)
        .tint(.primary)
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == "ayet", let i = Int(url.absoluteString.dropFirst(5)) else { return .systemAction }
            selected = i
            savedNote = false
            return .handled
        })
        // Mushafta olduğu gibi: sağa kaydırınca sonraki sayfa gelir.
        .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { drag in
            guard abs(drag.translation.width) > 80, abs(drag.translation.width) > 2 * abs(drag.translation.height) else { return }
            turn(drag.translation.width > 0 ? 1 : -1)
        })
    }

    private func text(of range: Range<Int>) -> AttributedString {
        var all = AttributedString()
        for i in range where i < quran.ayahs.count {
            let ayah = quran.ayahs[i]
            var arabic = ayah.arabic
            // Sure başındaki besmele kendi satırında durur; metin değişmez.
            if ayah.number == 1, ayah.surah != 1, ayah.surah != 9 {
                let words = arabic.split(separator: " ", omittingEmptySubsequences: false)
                if words.count > 4 {
                    var opening = AttributedString(words[..<4].joined(separator: " ") + "\n")
                    opening.font = .mushaf(fontSize)
                    all += opening
                    arabic = words[4...].joined(separator: " ")
                }
            }
            var part = AttributedString(arabic)
            part.font = .mushaf(fontSize)
            var number = AttributedString("\u{00A0}\(ayah.number)  ")
            number.font = .sky(14, .bold)
            number.foregroundColor = Self.numberColor
            var piece = part + number
            piece.link = URL(string: "ayet:\(i)")
            piece.underlineStyle = Text.LineStyle?.none
            if i == selected { piece.backgroundColor = Sky.amber.opacity(0.32) }
            all += piece
        }
        return all
    }

    private func turn(_ step: Int) {
        let next = page + step
        guard (1...Mushaf.pageCount).contains(next) else { return }
        let first = Mushaf.ayahs(onPage: next).lowerBound
        // Kaldığı sayfadan ilerliyorsa kaldığı yer de ilerler; göz atarken değişmez.
        if step > 0, place >= 0, Mushaf.page(of: place) == page {
            place = first
            model.goals.record(.hatim, 1, on: model.today)
        }
        page = next
        selected = first
        savedNote = false
    }

    /// Yeri kaydeder. Birkaç sayfa ilerlediyse okunan sayfalara sayılır; uzağa atlamak okumak değildir.
    private func save() {
        guard !savedNote else { return }
        let from = place >= 0 ? Mushaf.page(of: place) : page
        if page == Mushaf.pageCount {
            model.goals.record(.hatim, (0...20).contains(page - from) ? page - from + 1 : 1, on: model.today)
            place = 0
        } else {
            if (1...20).contains(page - from) { model.goals.record(.hatim, page - from, on: model.today) }
            place = selected
        }
        savedNote = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    // MARK: Alt bölüm

    private var panel: some View {
        let spot = Mushaf.location(of: selected)
        let ayah = quran.ayahs.indices.contains(selected) ? quran.ayahs[selected] : nil
        return VStack(alignment: .leading, spacing: Spacing.m - 4) {
            if let ayah, let meal = ayah.meal {
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        Text("\(Surahs.names[spot.surah - 1]) \(spot.number)").font(.sky(18, .bold, relativeTo: .headline))
                        Text(meal).font(.sky(17, relativeTo: .body))
                        if let note = quran.note(for: ayah) { Text(note).font(.sky(14, relativeTo: .footnote)).opacity(0.85) }
                        if let pack = quran.selectedPack { MealCredit(pack: pack).font(.sky(13, relativeTo: .caption)).tint(.white) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, quran.selectedPack?.isRightToLeft == true ? .rightToLeft : .leftToRight)
                }
                .id(selected)
                .frame(height: 150)
            } else {
                Text("\(Surahs.names[spot.surah - 1]) \(spot.number)").font(.sky(18, .bold, relativeTo: .headline))
            }
            HStack(spacing: Spacing.s) {
                pageButton("chevron.left", L("Sonraki sayfa"), 1).disabled(page == Mushaf.pageCount)
                Button(action: save) {
                    Text(savedNote ? L("Kaydedildi") : page == Mushaf.pageCount ? L("Hatmi bitirdim") : L("Burada kaldım"))
                        .font(.sky(17, .bold, relativeTo: .headline))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(.white)
                        .foregroundStyle(Sky.night)
                }
                pageButton("chevron.right", L("Önceki sayfa"), -1).disabled(page == 1)
            }
            .buttonStyle(.plain)
            // Arapça mushafta sonraki sayfa her dilde soldadır.
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, Spacing.m)
        .foregroundStyle(.white)
        .background(Sky.night)
    }

    private func pageButton(_ symbol: String, _ label: String, _ step: Int) -> some View {
        Button { turn(step) } label: {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .frame(width: 54, height: 50)
                .overlay(Rectangle().stroke(.white, lineWidth: 2))
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

/// Kaldığı yer: Kur'an boyunca ayet sırası (`Mushaf`); -1 ise henüz yok.
enum QuranPlace {
    static let storageKey = "kilit.kuran.place"
}
