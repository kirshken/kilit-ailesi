import SwiftUI
import KilitCore
import KilitDesign

/// Aile hatimleri. Her hatimde 30 cüz aile üyelerine dağıtılır; okunanlar işaretlenir.
struct HatimListView: View {
    @EnvironmentObject private var family: FamilyStore
    @Environment(\.kilitTheme) private var theme
    @State private var showNew = false
    @State private var title = ""
    @State private var hasTarget = false
    @State private var target = Date().addingTimeInterval(30 * 24 * 3600)

    var body: some View {
        Form {
            if family.snapshot.hatims.isEmpty {
                Section {
                    Text(L("Henüz hatim yok. Yeni bir hatim başlatın; cüzleri ailenize dağıtın."))
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                ForEach(family.snapshot.hatims) { hatim in
                    NavigationLink {
                        HatimDetailView(hatimID: hatim.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(hatim.title).font(.headline)
                                Spacer()
                                Text(hatim.isComplete ? L("Tamamlandı") : "\(hatim.doneCount)/\(Hatim.cuzCount)")
                                    .foregroundStyle(.secondary).monospacedDigit()
                            }
                            ProgressView(value: Double(hatim.doneCount), total: Double(Hatim.cuzCount))
                                .tint(theme.accent)
                        }
                    }
                }
            }
            Section {
                Button {
                    showNew = true
                } label: {
                    Label(L("Yeni hatim başlat"), systemImage: "plus")
                }
            }
        }
        .navigationTitle(L("Aile hatmi"))
        .scrollContentBackground(.hidden)
        .background(theme.background.ignoresSafeArea())
        .refreshable { await family.refresh() }
        .sheet(isPresented: $showNew) { newHatimSheet }
    }

    private var newHatimSheet: some View {
        NavigationStack {
            Form {
                TextField(L("Adı (ör. Ramazan hatmi)"), text: $title)
                Toggle(L("Bitirme hedefi"), isOn: $hasTarget)
                if hasTarget {
                    DatePicker(L("Hedef"), selection: $target, in: Date()..., displayedComponents: .date)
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
    @Environment(\.kilitTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var selected: HatimCuz?
    @State private var confirmDelete = false

    private var hatim: Hatim? { family.snapshot.hatims.first { $0.id == hatimID } }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    var body: some View {
        ScrollView {
            if let hatim {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    header(hatim)
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(hatim.cuzler) { cuz in
                            Button { selected = cuz } label: { cell(cuz) }
                                .buttonStyle(.plain)
                        }
                    }
                    actions(hatim)
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.l)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle(hatim?.title ?? "Hatim")
        .navigationBarTitleDisplayMode(.inline)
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
        Card {
            SectionLabel(L("İlerleme"))
            Text(hatim.isComplete ? L("Hatim tamamlandı. Allah kabul etsin.") : L("\(hatim.doneCount) / \(Hatim.cuzCount) cüz okundu"))
                .font(.title3.bold())
            ProgressView(value: Double(hatim.doneCount), total: Double(Hatim.cuzCount)).tint(theme.accent)
            if let target = hatim.targetDate {
                Text(L("Hedef: \(target.formatted(date: .long, time: .omitted))")).font(.footnote).foregroundStyle(.secondary)
            }
            let mine = hatim.assigned(to: family.myName)
            if !mine.isEmpty {
                Text(L("Sizin cüzleriniz: \(mine.map { String($0.number) }.joined(separator: ", "))"))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.top, Spacing.s)
    }

    private func cell(_ cuz: HatimCuz) -> some View {
        let isMine = cuz.assignee == family.myName && !family.myName.isEmpty
        return VStack(spacing: 2) {
            Text("\(cuz.number)").font(.headline).monospacedDigit()
            Text(cuz.assignee ?? L("boş")).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(cuz.assignee == nil ? Color.secondary : Color.primary)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(cuz.isDone ? theme.accent.opacity(0.85) : (isMine ? theme.accentSoft : theme.card))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isMine ? theme.accent : theme.track.opacity(0.6), lineWidth: isMine ? 1.5 : 0.5)
        )
        .foregroundStyle(cuz.isDone ? Color.white : Color.primary)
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
            SecondaryButton(L("Bana bir cüz ver")) {
                let me = family.myName
                change { h in h.takeNext(for: me).map { c in [c] } ?? [] }
            }
            if family.role == .organizer, family.hatimNames.count > 1 {
                SecondaryButton(L("Boş cüzleri aileye dağıt")) {
                    let names = family.hatimNames
                    change { h in h.distribute(among: names) }
                }
            }
        }
        if family.role == .organizer {
            Button(L("Hatmi sil"), role: .destructive) { confirmDelete = true }
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.s)
        }
    }

    private func change(_ edit: @escaping (inout Hatim) -> [HatimCuz]) {
        let id = hatimID
        Task { await family.updateHatim(id, edit) }
    }
}
