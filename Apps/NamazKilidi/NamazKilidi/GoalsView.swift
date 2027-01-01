import SwiftUI
import KilitCore
import KilitDesign

/// Hedef sekmesi: Ramazan'a kalan gün ve üç aylar, cümle biçiminde günlük hedefler.
struct GoalsView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(QuranPlace.storageKey) private var place = -1
    @State private var writesOwn = false
    @State private var ownText = ""

    private enum Route: Hashable { case zikir, kaza, ramadan }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    ForEach(model.goals.goals) { row($0) }
                    links
                    suggestions
                }
            }
            // İçerik kayınca saatin altına girmesin.
            .overlay(alignment: .top) { Sky.amber.ignoresSafeArea(edges: .top).frame(height: 0) }
            .background(Sky.paper.ignoresSafeArea())
            .statusBarText(.dark)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .zikir: ZikirView()
                case .kaza: KazaView()
                case .ramadan: RamadanView()
                }
            }
        }
        .alert(L("Kendi hedefim"), isPresented: $writesOwn) {
            TextField(L("Her gün ne yapacaksınız?"), text: $ownText)
            Button(L("Ekle")) {
                let text = ownText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { model.goals.add(Goal(kind: .custom, text: text)) }
                ownText = ""
            }
            Button(L("Vazgeç"), role: .cancel) { ownText = "" }
        }
    }

    // MARK: Üç aylar

    private var daysToRamadan: Int? {
        guard let first = model.ramadanDays.first, first > model.today,
              let a = model.today.startDate(calendar: model.calendar), let b = first.startDate(calendar: model.calendar) else { return nil }
        return model.calendar.dateComponents([.day], from: a, to: b).day
    }

    private var header: some View {
        let months = ThreeMonths.months(before: model.ramadanDays, calendar: model.calendar)
        let started = months.first?.days.first.map { $0 <= model.today } ?? false
        return NavigationLink(value: Route.ramadan) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(daysToRamadan.map { L("Ramazan'a \($0) gün") }
                         ?? L("Ramazan'ın \((model.ramadanDays.firstIndex(of: model.today) ?? 0) + 1). günü"))
                        .font(.sky(42, .heavy, relativeTo: .largeTitle))
                        .tracking(-1.5)
                        .minimumScaleFactor(0.6)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: Spacing.s)
                    Image(systemName: "arrow.forward").font(.title3.weight(.bold))
                }
                if started {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(months, id: \.hijriMonth) { month in
                            HStack(spacing: 10) {
                                Text(HijriDate.monthNames[month.hijriMonth - 1])
                                    .font(.sky(15, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                                    .frame(width: 76, alignment: .leading)
                                HStack(spacing: 2) {
                                    ForEach(month.days, id: \.self) { day in
                                        Rectangle()
                                            .fill(day == model.today ? Sky.sunset : day < model.today ? Sky.ink : Color(red: 1, green: 0.85, blue: 0.6))
                                            .frame(height: 20)
                                    }
                                }
                            }
                        }
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .accessibilityHidden(true)
                }
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(Sky.ink)
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sky.amber)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Hedefler

    private func count(_ goal: Goal) -> Int { model.goals.count(goal.kind, on: model.today) }

    private func amount(_ goal: Goal) -> Int {
        guard goal.kind == .hatim else { return goal.amount }
        let days = HatimPace.days(until: goal.hatimTarget, today: model.today, ramadan: model.ramadanDays, calendar: model.calendar)
        return HatimPace.pagesPerDay(page: Mushaf.page(of: max(0, place)), readToday: count(goal), days: days)
    }

    private func sentence(_ goal: Goal) -> AttributedString {
        let n = amount(goal)
        let value: String
        let text: String
        switch goal.kind {
        case .hatim:
            value = L("\(n) sayfa")
            switch goal.hatimTarget {
            case .bayram: text = L("Günde \(value) okuyup bayrama hatim yetiştireceğim.")
            case .kadir: text = L("Günde \(value) okuyup Kadir Gecesi'ne hatim yetiştireceğim.")
            case .month: text = L("Günde \(value) okuyup bir ayda hatim yapacağım.")
            }
        case .kaza: value = L("\(n) vakit"); text = L("Günde \(value) kaza namazı kılacağım.")
        case .zikir: value = L("\(n) zikir"); text = L("Günde \(value) çekeceğim.")
        case .weeklyFast: value = ""; text = L("Pazartesi ve perşembe oruç tutacağım.")
        case .ramadanFast: value = ""; text = L("Ramazan orucunu tutacağım.")
        case .teravih: value = ""; text = L("Teravih namazını kılacağım.")
        case .custom: value = ""; text = goal.text
        }
        var result = AttributedString(text)
        result.font = .sky(23, .semibold, relativeTo: .title3)
        if !value.isEmpty, let range = result.range(of: value) {
            result[range].font = .sky(23, .heavy, relativeTo: .title3)
            result[range].underlineStyle = Text.LineStyle(pattern: .solid, color: Sky.amber)
        }
        return result
    }

    private func note(_ goal: Goal) -> String? {
        let n = count(goal)
        switch goal.kind {
        case .hatim: return L("Bugün okunan sayfa: \(n)")
        case .kaza: return L("Bugün kılınan kaza: \(n)")
        case .zikir: return L("Bugün çekilen: \(n)")
        case .weeklyFast: return isFastDay ? L("Bugün oruç günü") : nil
        case .ramadanFast: return L("Tutulan gün: \(model.ramadanDays.filter { model.ramadan.fasts[$0] == .kept }.count)")
        case .teravih: return L("Kılınan gece: \(model.ramadanDays.filter { model.ramadan.teravih.contains($0) }.count)")
        case .custom: return nil
        }
    }

    private var isFastDay: Bool {
        guard let date = model.today.startDate(calendar: model.calendar) else { return false }
        return [2, 5].contains(model.calendar.component(.weekday, from: date))
    }

    /// Bugün işaretlenebilir mi: pazartesi-perşembe ve Ramazan hedefleri yalnız kendi günlerinde.
    private func isDue(_ goal: Goal) -> Bool {
        switch goal.kind {
        case .weeklyFast: return isFastDay
        case .ramadanFast, .teravih: return RamadanCalendar.isRamadan(model.today)
        default: return true
        }
    }

    private func isDone(_ goal: Goal) -> Bool {
        switch goal.kind {
        case .ramadanFast: return model.ramadan.fasts[model.today] == .kept
        case .teravih: return model.ramadan.teravih.contains(model.today)
        default: return model.goals.isTicked(goal.id, on: model.today) || (goal.isCounted && count(goal) >= amount(goal))
        }
    }

    private func toggle(_ goal: Goal) {
        switch goal.kind {
        case .ramadanFast: model.ramadan.setFast(isDone(goal) ? nil : .kept, on: model.today)
        case .teravih: model.ramadan.toggleTeravih(model.today)
        default: model.goals.toggle(goal.id, on: model.today)
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func row(_ goal: Goal) -> some View {
        let done = isDone(goal)
        return HStack(spacing: 12) {
            Menu {
                options(goal)
                Button(L("Hedefi kaldır"), role: .destructive) { model.goals.remove(goal.id) }
            } label: {
                VStack(alignment: .leading, spacing: Spacing.lines(4)) {
                    Text(sentence(goal)).fixedSize(horizontal: false, vertical: true)
                    if let note = note(goal) {
                        Text(note).font(.sky(15, relativeTo: .subheadline)).foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .foregroundStyle(.primary)
            .accessibilityHint(L("Değiştirmek için dokunun"))
            if isDue(goal) {
                Button { toggle(goal) } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 32, weight: .medium))
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(done ? L("Bugün tamam") : L("Bugünü işaretle"))
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .frame(minHeight: 96)
        .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
    }

    @ViewBuilder private func options(_ goal: Goal) -> some View {
        switch goal.kind {
        case .hatim:
            Picker(L("Hedef"), selection: Binding(get: { goal.hatimTarget }, set: { var g = goal; g.hatimTarget = $0; model.goals.update(g) })) {
                Text(L("Bayrama yetişsin")).tag(Goal.HatimTarget.bayram)
                Text(L("Kadir Gecesi'ne yetişsin")).tag(Goal.HatimTarget.kadir)
                Text(L("Bir ayda bitsin")).tag(Goal.HatimTarget.month)
            }
        case .kaza, .zikir:
            Picker(L("Hedef"), selection: Binding(get: { goal.amount }, set: { var g = goal; g.amount = $0; model.goals.update(g) })) {
                ForEach(goal.kind == .kaza ? Goal.kazaChoices : Goal.zikirChoices, id: \.self) { n in
                    Text(goal.kind == .kaza ? L("\(n) vakit") : L("\(n) zikir")).tag(n)
                }
            }
        default: EmptyView()
        }
    }

    // MARK: Alt bölüm

    private var links: some View {
        VStack(spacing: 0) {
            NavigationLink(value: Route.zikir) {
                SkyRow(title: L("Tesbih çek")) { Text(model.zikir.selected.name) }
            }
            NavigationLink(value: Route.kaza) {
                SkyRow(title: L("Kaza")) { Text(L("\(model.kaza.total) kaza")) }
            }
        }
        .buttonStyle(.plain)
    }

    private var suggestions: some View {
        let used = Set(model.goals.goals.map(\.kind))
        return VStack(alignment: .leading, spacing: 0) {
            Text(L("Hedef ekle")).font(.sky(22, .heavy, relativeTo: .title2)).padding(.top, 26).padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(Goal.Kind.allCases.filter { $0 == .custom || !used.contains($0) }, id: \.self) { kind in
                Button {
                    if kind == .custom { writesOwn = true } else {
                        withAnimation { model.goals.add(.starting(kind)) }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus").font(.body.weight(.bold))
                        Text(kind.title).font(.sky(18, .semibold))
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 30)
    }
}

extension Goal {
    /// Yeni eklenen hedefin başlangıç miktarı.
    static func starting(_ kind: Kind) -> Goal { Goal(kind: kind, amount: kind == .kaza ? 1 : kind == .zikir ? 100 : 0) }
}

extension Goal.Kind {
    var title: String {
        switch self {
        case .hatim: return L("Kur'an hatmi")
        case .kaza: return L("Kaza namazı")
        case .zikir: return L("Günlük zikir")
        case .weeklyFast: return L("Pazartesi ve perşembe orucu")
        case .ramadanFast: return L("Ramazan orucu")
        case .teravih: return L("Teravih")
        case .custom: return L("Kendi hedefim")
        }
    }

    /// Girişte hedefin altında yazan kısa açıklama.
    var summary: String {
        switch self {
        case .hatim: return L("Bayrama yetişecek kadar sayfa; okudukça sayılır.")
        case .kaza: return L("Günde bir vakit; kaza ekranında işaretledikçe sayılır.")
        case .zikir: return L("Günde 100; zikir çektikçe sayılır.")
        case .weeklyFast: return L("Oruç günlerinde siz işaretlersiniz.")
        case .ramadanFast: return L("Ramazan boyunca günlük işaret.")
        case .teravih: return L("Ramazan gecelerinde günlük işaret.")
        case .custom: return ""
        }
    }
}
