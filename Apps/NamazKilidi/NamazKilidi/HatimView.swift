import SwiftUI
import KilitCore
import KilitDesign

/// Hatmin 30 cüzü ince bir şeritte: dolu olanlar okundu.
struct HatimStrip: View {
    let hatim: Hatim
    var filled = Sky.amber
    var empty = Color.secondary.opacity(0.25)

    var body: some View {
        HStack(spacing: 2) {
            ForEach(hatim.cuzler) { cuz in
                Rectangle().fill(cuz.isDone ? filled : empty)
            }
        }
        .frame(height: 18)
        .accessibilityElement()
        .accessibilityLabel(L("\(hatim.doneCount) / \(Hatim.cuzCount) cüz okundu"))
    }
}

/// Aile hatimleri. Her hatimde 30 cüz aile üyelerine dağıtılır; okunanlar işaretlenir.
struct HatimListView: View {
    @EnvironmentObject private var family: FamilyStore
    @State private var showNew = false
    @State private var title = ""
    @State private var hasTarget = false
    @State private var target = Date().addingTimeInterval(30 * 24 * 3600)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if family.snapshot.hatims.isEmpty {
                    SkySection {
                        Text(L("Henüz hatim yok. Yeni bir hatim başlatın; cüzleri ailenize dağıtın."))
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(family.snapshot.hatims) { hatim in
                    NavigationLink {
                        HatimDetailView(hatimID: hatim.id)
                    } label: {
                        SkyRow(title: hatim.title) {
                            Text(hatim.isComplete ? L("Tamamlandı") : L("\(hatim.doneCount) / \(Hatim.cuzCount) cüz okundu"))
                            HatimStrip(hatim: hatim).padding(.top, 4).accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.plain)
                }
                IntroButton(L("Yeni hatim başlat"), .ikindi) { showNew = true }.padding(22)
            }
        }
        .skyPage(L("Aile hatmi"), color: Sky.amber)
        .refreshable { await family.refresh() }
        .sheet(isPresented: $showNew) { newHatimSheet }
    }

    private var newHatimSheet: some View {
        NavigationStack {
            Form {
                TextField(L("Adı (ör. Ramazan hatmi)"), text: $title)
                Toggle(L("Bitirme hedefi"), isOn: $hasTarget)
                if hasTarget {
                    DatePicker(L("Bitirme hedefi"), selection: $target, in: Date()..., displayedComponents: .date)
                }
            }
            .navigationTitle(L("Yeni hatim"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { showNew = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Başlat")) {
                        let t = title
                        let d = hasTarget ? target : nil
                        showNew = false
                        title = ""
                        Task { await family.createHatim(title: t, targetDate: d) }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct HatimDetailView: View {
    let hatimID: String
    @EnvironmentObject private var family: FamilyStore
    @Environment(\.dismiss) private var dismiss
    @State private var selected: HatimCuz?
    @State private var confirmDelete = false

    private var hatim: Hatim? { family.snapshot.hatims.first { $0.id == hatimID } }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 5)

    var body: some View {
        ScrollView {
            if let hatim {
                VStack(alignment: .leading, spacing: 0) {
                    header(hatim)
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(hatim.cuzler) { cuz in
                            Button { selected = cuz } label: { cell(cuz) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 20)
                    VStack(spacing: Spacing.s) { actions(hatim) }
                        .padding(.horizontal, 22)
                }
                .padding(.bottom, Spacing.l)
            }
        }
        .skyPage(hatim?.title ?? L("Aile hatmi"), color: Sky.amber)
        .refreshable { await family.refresh() }
        .confirmationDialog(selected.map { L("\($0.number). cüz") } ?? "", isPresented: Binding(
            get: { selected != nil }, set: { if !$0 { selected = nil } }
        ), titleVisibility: .visible, presenting: selected) { cuz in
            cuzActions(cuz)
        }
        .confirmationDialog(L("Hatim silinsin mi?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("Sil"), role: .destructive) {
                guard let hatim else { return }
                Task {
                    await family.deleteHatim(hatim)
                    dismiss()
                }
            }
        }
    }

    private func header(_ hatim: Hatim) -> some View {
        SkyBanner(color: Sky.amber) {
            Text(verbatim: "\(hatim.doneCount)/\(Hatim.cuzCount)")
                .font(.custom("Schibsted Grotesk", fixedSize: 76).weight(.heavy))
                .tracking(-1)
                .environment(\.layoutDirection, .leftToRight)
            Text(hatim.isComplete ? L("Hatim tamamlandı. Allah kabul etsin.") : L("cüz okundu"))
                .font(.sky(20, .bold, relativeTo: .title3))
            Group {
                if let target = hatim.targetDate {
                    Text(L("Hedef: \(target.formatted(date: .long, time: .omitted))"))
                }
                let mine = hatim.assigned(to: family.myName)
                if !mine.isEmpty {
                    Text(L("Sizin cüzleriniz: \(mine.map { String($0.number) }.joined(separator: ", "))"))
                }
            }
            .font(.sky(16, relativeTo: .callout))
        }
    }

    /// Lacivert okundu, sarı sizin, çerçeve başkasının ya da boş.
    private func cell(_ cuz: HatimCuz) -> some View {
        let isMine = cuz.assignee == family.myName && !family.myName.isEmpty
        let text: Color = cuz.isDone ? .white : isMine ? Sky.ink : .primary
        return VStack(spacing: 2) {
            Text("\(cuz.number)").font(.sky(20, .heavy, relativeTo: .title3))
            Text(cuz.assignee ?? L("boş")).font(.sky(12, relativeTo: .caption2)).lineLimit(1).minimumScaleFactor(0.7)
                .opacity(cuz.assignee == nil && !cuz.isDone ? 0.6 : 1)
        }
        .padding(.horizontal, 3)
        .foregroundStyle(text)
        .frame(maxWidth: .infinity, minHeight: 62)
        .background(cuz.isDone ? Sky.night : isMine ? Sky.amber : Color.clear)
        .overlay(Rectangle().strokeBorder(isMine && cuz.isDone ? Sky.amber : Sky.line, lineWidth: isMine && cuz.isDone ? 3 : 1))
        .contentShape(Rectangle())
        .accessibilityLabel(L("\(cuz.number). cüz, \(cuz.assignee ?? L("boş"))\(cuz.isDone ? L(", okundu") : "")"))
    }

    @ViewBuilder private func cuzActions(_ cuz: HatimCuz) -> some View {
        let me = family.myName
        if cuz.isDone {
            Button(L("Okunmadı olarak işaretle")) { change { h in h.setDone(cuz.number, false).map { c in [c] } ?? [] } }
        } else {
            Button(L("Okudum")) {
                change { h in
                    var changed: [HatimCuz] = []
                    if h.cuz(cuz.number)?.assignee == nil, let c = h.assign(cuz.number, to: me) { changed.append(c) }
                    if let c = h.setDone(cuz.number, true) { changed.append(c) }
                    return changed
                }
            }
            if cuz.assignee != me {
                Button(L("Bu cüzü ben okuyayım")) { change { h in h.assign(cuz.number, to: me).map { c in [c] } ?? [] } }
            }
            if cuz.assignee != nil {
                Button(L("Boşa çıkar")) { change { h in h.assign(cuz.number, to: nil).map { c in [c] } ?? [] } }
            }
        }
    }

    @ViewBuilder private func actions(_ hatim: Hatim) -> some View {
        if !hatim.unassigned.isEmpty {
            SkyButton(L("Bana bir cüz ver"), on: true) {
                let me = family.myName
                change { h in h.takeNext(for: me).map { c in [c] } ?? [] }
            }
            if family.role == .organizer, family.hatimNames.count > 1 {
                SkyButton(L("Boş cüzleri aileye dağıt")) {
                    let names = family.hatimNames
                    change { h in h.distribute(among: names) }
                }
            }
        }
        if family.role == .organizer {
            Button(L("Hatmi sil"), role: .destructive) { confirmDelete = true }
                .font(.sky(17, .bold))
                .frame(maxWidth: .infinity, minHeight: 48)
        }
    }

    private func change(_ edit: @escaping (inout Hatim) -> [HatimCuz]) {
        let id = hatimID
        Task { await family.updateHatim(id, edit) }
    }
}
