import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

/// Aile ekranı. Aile kurmak, davet etmek, çocuğun kilidini yönetmek, iftar sofrası ve hatim.
/// Veri Apple'ın iCloud paylaşımıyla taşınır; hesap açılmaz, geliştiricinin sunucusu yoktur.
struct FamilyView: View {
    @EnvironmentObject private var family: FamilyStore
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @State private var confirmLeave = false

    var body: some View {
        Form {
            if let error = family.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.icloud").foregroundStyle(.secondary)
                }
            }
            switch (family.membership, family.role) {
            case (.none, _):
                FamilyIntroSections()
            case (.some(_), .none):
                JoinFamilySections()
            case (.some(_), .organizer?):
                organizerSections
            case (.some(_), .member?):
                memberSections
            case (.some(_), .child?):
                ChildSections()
            }
            if family.membership != nil, !family.needsJoinSetup {
                Section {
                    Button(role: .destructive) { confirmLeave = true } label: {
                        Text(family.role == .organizer ? "Aileyi kapat" : "Aileden ayrıl")
                    }
                } footer: {
                    Text(family.role == .organizer
                         ? "Aile kapatılınca davet, çocuk planları ve hatimler iCloud'dan silinir. Çocukların telefonundaki kilit ayarları son hâliyle kalır."
                         : "Ayrılınca adınız aile listesinden çıkar, okumadığınız cüzler boşa düşer.")
                }
            }
        }
        .navigationTitle("Aile")
        .scrollContentBackground(.hidden)
        .background(theme.background.ignoresSafeArea())
        .disabled(family.isBusy)
        .overlay { if family.isBusy { ProgressView() } }
        .refreshable { await family.refresh() }
        .task { await family.refresh() }
        .confirmationDialog(family.role == .organizer ? "Aile kapatılsın mı?" : "Aileden ayrılınsın mı?",
                            isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(family.role == .organizer ? "Aileyi kapat" : "Ayrıl", role: .destructive) {
                Task { await family.leave() }
            }
        }
    }

    // MARK: Kurucu

    @ViewBuilder private var organizerSections: some View {
        Section {
            Text(family.familyName).font(.headline)
            Button {
                Task { await family.presentInvite() }
            } label: {
                Label("Aileye davet et", systemImage: "person.crop.circle.badge.plus")
            }
        } footer: {
            Text("Davet bağlantısını Mesajlar ya da Mail ile gönderin. Katılmak için Namaz Kilidi'nin yüklü olması ve iCloud'a giriş yapılmış olması yeterli.")
        }

        Section("Aile üyeleri") {
            ForEach(family.snapshot.members) { member in
                HStack {
                    Text(member.name)
                    Spacer()
                    Text(member.role.displayName).foregroundStyle(.secondary)
                }
            }
        }

        ChildrenSection()
        IftarFamilySection()
        HatimLinkSection()
    }

    // MARK: Yetişkin üye

    @ViewBuilder private var memberSections: some View {
        Section {
            Text(family.familyName).font(.headline)
            Text("\(family.myName) olarak katıldınız.").foregroundStyle(.secondary)
        }
        IftarMemberSection()
        HatimLinkSection()
    }
}

// MARK: - Aile yokken

private struct FamilyIntroSections: View {
    @EnvironmentObject private var family: FamilyStore
    @State private var familyName = ""
    @State private var myName = ""

    var body: some View {
        Section {
            InfoRow(systemImage: "person.2.fill", title: "Birlikte",
                    message: "Ailenizle hatim okuyun, Ramazan'da iftar sofrasında telefonlar kilitlensin.")
            InfoRow(systemImage: "lock.shield", title: "13-17 yaş çocuklar için",
                    message: "Çocuğunuzun namaz kilidini kendi telefonunuzdan ayarlayın. Apple Aile Paylaşımı'nda çocuk hesabı gerekir.")
            InfoRow(systemImage: "icloud", title: "Hesap yok, sunucu yok",
                    message: "Aile bilgisi Apple'ın iCloud paylaşımıyla yalnız aile üyeleri arasında taşınır. Biz göremeyiz.")
        }
        Section {
            TextField("Ailenin adı (ör. Sağlam ailesi)", text: $familyName)
            TextField("Ailedeki adınız (ör. Babam)", text: $myName)
            Button("Aileyi kur") {
                Task { await family.createFamily(name: familyName, myName: myName) }
            }
            .disabled(familyName.trimmingCharacters(in: .whitespaces).isEmpty || myName.trimmingCharacters(in: .whitespaces).isEmpty)
        } header: {
            Text("Aile kur")
        } footer: {
            Text("Davet aldıysanız aileyi kurmayın; davet bağlantısına dokunmanız yeterli.")
        }
    }
}

// MARK: - Davetle katılırken

private struct JoinFamilySections: View {
    @EnvironmentObject private var family: FamilyStore
    @State private var name = ""
    @State private var childSlot: ChildLockPlan?
    @State private var isChild = false

    var body: some View {
        Section {
            Text("\(family.familyName) ailesine davet edildiniz.").font(.headline)
            TextField("Ailedeki adınız", text: $name)
        }
        Section {
            Picker("Bu telefon kimin?", selection: $isChild) {
                Text("Yetişkin").tag(false)
                Text("Çocuk (13-17)").tag(true)
            }
            .pickerStyle(.segmented)
            if isChild {
                if family.openChildSlots.isEmpty {
                    Text("Ebeveyniniz henüz çocuk eklemedi. Ebeveyninizden Aile ekranında \u{201C}Çocuk ekle\u{201D}ye dokunmasını isteyin, sonra bu ekranı aşağı çekerek yenileyin.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Picker("Ben", selection: $childSlot) {
                        Text("Seçin").tag(ChildLockPlan?.none)
                        ForEach(family.openChildSlots) { Text($0.name).tag(ChildLockPlan?.some($0)) }
                    }
                }
            }
        } footer: {
            Text(isChild
                 ? "Çocuk telefonunda kilit zamanlarını ebeveyn belirler. Kurulumda ebeveynin bu telefonda kendi Apple hesabıyla onay vermesi gerekir."
                 : "Yetişkinler hatme ve isterlerse iftar sofrası kilidine katılır. Kendi kilit ayarlarınız sizde kalır.")
        }
        Section {
            Button("Katıl") {
                Task { await family.completeJoin(name: name.isEmpty ? (childSlot?.name ?? "") : name,
                                                 childSlot: isChild ? childSlot : nil) }
            }
            .disabled((name.trimmingCharacters(in: .whitespaces).isEmpty && childSlot == nil) || (isChild && childSlot == nil))
        }
        .onChange(of: childSlot) { slot in
            if let slot, name.isEmpty { name = slot.name }
        }
    }
}

// MARK: - Çocuk telefonu

private struct ChildSections: View {
    @EnvironmentObject private var family: FamilyStore
    @EnvironmentObject private var model: AppModel
    @State private var showPicker = false

    var body: some View {
        let approved = family.membership?.childAuthorizationApproved == true && model.isAuthorized
        Section {
            Text(family.familyName).font(.headline)
            Text("\(family.myName) olarak katıldınız. Kilit zamanlarını ebeveyniniz belirler.")
                .foregroundStyle(.secondary)
        }
        Section {
            if approved {
                Label("Ebeveyn onayı verildi", systemImage: "checkmark.shield.fill")
            } else {
                Button {
                    Task { await family.approveChildLock() }
                } label: {
                    Label("Ebeveyn onayını iste", systemImage: "person.badge.shield.checkmark")
                }
            }
            if approved {
                if model.hasSelection {
                    Label("Kilitlenecek uygulamalar seçildi", systemImage: "checkmark.circle.fill")
                }
                if family.canChangeSelection {
                    Button(model.hasSelection ? "Kilitlenecek uygulamaları değiştir" : "Kilitlenecek uygulamaları seç") {
                        showPicker = true
                    }
                }
            }
        } header: {
            Text("Kilit kurulumu")
        } footer: {
            Text("Onayı ebeveyniniz bu telefonda kendi Apple hesabıyla verir. Onaydan sonra kilit izni ve uygulama ebeveyn onayı olmadan kaldırılamaz. Hangi uygulamaları seçtiğiniz bu telefondan çıkmaz; ebeveyniniz yalnızca kilidin kurulduğunu görür.")
        }
        if let plan = AppConfig.makeState().appliedChildPlan {
            Section("Ebeveyninizin belirlediği kilit") {
                PlanSummary(settings: plan.settings)
            }
        }
        IftarChildSection()
        HatimLinkSection()
            .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
    }
}

struct PlanSummary: View {
    let settings: LockSettings

    var body: some View {
        let prayers = Prayer.allCases.filter { settings.enabledPrayers.contains($0) }.map(\.displayName)
        VStack(alignment: .leading, spacing: 4) {
            Text(prayers.isEmpty ? "Kilitli vakit yok" : prayers.joined(separator: ", "))
            Text(timing).font(.footnote).foregroundStyle(.secondary)
            if settings.strictMode { Text("Katı mod açık").font(.footnote).foregroundStyle(.secondary) }
            if let until = settings.pausedUntil, until > Date() {
                Text("Duraklatıldı: \(until.formatted(date: .abbreviated, time: .shortened)) tarihine kadar")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var timing: String {
        let start: String
        switch settings.delayMinutes {
        case 0: start = "vakit girince"
        case ..<0: start = "vakitten \(-settings.delayMinutes) dk önce"
        default: start = "vakitten \(settings.delayMinutes) dk sonra"
        }
        return "Kilit \(start) başlar, en fazla \(settings.maxLockMinutes) dk sürer."
    }
}

// MARK: - Ebeveyn: çocuklar

private struct ChildrenSection: View {
    @EnvironmentObject private var family: FamilyStore
    @State private var newChildName = ""
    @State private var showAdd = false

    var body: some View {
        Section {
            ForEach(family.snapshot.childPlans) { plan in
                NavigationLink {
                    ChildPlanEditor(plan: plan)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.name)
                        Text(status(for: plan)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            Button {
                showAdd = true
            } label: {
                Label("Çocuk ekle", systemImage: "plus")
            }
        } header: {
            Text("Çocuklar (13-17 yaş)")
        } footer: {
            Text("Çocuğu ekleyin, sonra daveti onun telefonuna gönderin. Çocuk davete katılırken adını seçer; ilk kurulumda onun telefonunda kendi Apple hesabınızla onay verirsiniz.")
        }
        .alert("Çocuk ekle", isPresented: $showAdd) {
            TextField("Adı", text: $newChildName)
            Button("Ekle") {
                let name = newChildName
                newChildName = ""
                Task { _ = await family.addChild(name: name) }
            }
            Button("Vazgeç", role: .cancel) { newChildName = "" }
        }
    }

    private func status(for plan: ChildLockPlan) -> String {
        guard let member = family.member(forChild: plan.childKey) else { return "Henüz katılmadı" }
        return member.lockReady ? "Kilit kurulu" : "Katıldı, kilit kurulumu bekleniyor"
    }
}

/// Ebeveynin çocuk için kilit zamanlarını ayarladığı ekran. Kaydedince çocuğun telefonuna iCloud ile gider.
struct ChildPlanEditor: View {
    @EnvironmentObject private var family: FamilyStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.kilitTheme) private var theme
    @State private var plan: ChildLockPlan
    @State private var confirmRemove = false

    init(plan: ChildLockPlan) {
        _plan = State(initialValue: plan)
    }

    var body: some View {
        Form {
            Section("Kilitlenecek vakitler") {
                ForEach(Prayer.allCases, id: \.self) { prayer in
                    Toggle(prayer.displayName, isOn: Binding(
                        get: { plan.settings.enabledPrayers.contains(prayer) },
                        set: { on in
                            if on { plan.settings.enabledPrayers.insert(prayer) }
                            else { plan.settings.enabledPrayers.remove(prayer) }
                        }
                    ))
                }
            }
            Section("Kilit zamanı") {
                LockTimingPicker(delayMinutes: $plan.settings.delayMinutes, maxLockMinutes: $plan.settings.maxLockMinutes)
                Toggle("Katı mod (günde 1 acil açma, 30 sn bekleme)", isOn: $plan.settings.strictMode)
            }
            Section {
                if let until = plan.settings.pausedUntil, until > Date() {
                    Text("Duraklatıldı: \(until.formatted(date: .abbreviated, time: .shortened)) tarihine kadar")
                    Button("Şimdi devam et") { plan.settings.pausedUntil = nil }
                } else {
                    Button("24 saat duraklat") { plan.settings.pausedUntil = Date().addingTimeInterval(24 * 3600) }
                    Button("3 gün duraklat") { plan.settings.pausedUntil = Date().addingTimeInterval(72 * 3600) }
                }
            } header: {
                Text("Duraklat")
            } footer: {
                Text("Özel hal, yolculuk ya da hastalıkta kilitleri buradan duraklatın; çocuğun telefonunda duraklatma yoktur.")
            }
            Section {
                Toggle("Çocuk kilitlenecek uygulamaları değiştirebilsin", isOn: $plan.allowSelectionChange)
            } footer: {
                Text("Uygulamalar çocuğun telefonunda seçilir ve oradan çıkmaz. Seçimi birlikte yaptıktan sonra bunu kapatabilirsiniz.")
            }
            Section {
                Button("Kaydet ve gönder") {
                    Task {
                        await family.saveChildPlan(plan)
                        if family.errorMessage == nil { dismiss() }
                    }
                }
            } footer: {
                Text("Çocuğun telefonu internete bağlıyken birkaç dakika içinde uygulanır.")
            }
            Section {
                Button("Çocuğu aileden çıkar", role: .destructive) { confirmRemove = true }
            }
        }
        .navigationTitle(plan.name)
        .scrollContentBackground(.hidden)
        .background(theme.background.ignoresSafeArea())
        .disabled(family.isBusy)
        .confirmationDialog("\(plan.name) aileden çıkarılsın mı?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Çıkar", role: .destructive) {
                Task {
                    await family.removeChild(plan)
                    dismiss()
                }
            }
        } message: {
            Text("Kilit ayarları çocuğun telefonunda son hâliyle kalır, ama artık siz yönetemezsiniz.")
        }
    }
}

// MARK: - İftar sofrası

private struct IftarFamilySection: View {
    @EnvironmentObject private var family: FamilyStore

    var body: some View {
        let current = family.snapshot.info?.iftarTable ?? IftarTableSettings()
        Section {
            Toggle("İftar sofrası kilidi", isOn: Binding(
                get: { current.isEnabled },
                set: { on in Task { await family.saveFamilyIftar(IftarTableSettings(isEnabled: on, minutesBefore: current.minutesBefore, minutesAfter: current.minutesAfter)) } }
            ))
            if current.isEnabled {
                Picker("İftardan önce", selection: Binding(
                    get: { current.minutesBefore },
                    set: { v in Task { await family.saveFamilyIftar(IftarTableSettings(isEnabled: true, minutesBefore: v, minutesAfter: current.minutesAfter)) } }
                )) {
                    ForEach(IftarTableSettings.beforeOptions, id: \.self) { Text($0 == 0 ? "İftarda" : "\($0) dk önce").tag($0) }
                }
                Picker("İftardan sonra", selection: Binding(
                    get: { current.minutesAfter },
                    set: { v in Task { await family.saveFamilyIftar(IftarTableSettings(isEnabled: true, minutesBefore: current.minutesBefore, minutesAfter: v)) } }
                )) {
                    ForEach(IftarTableSettings.afterOptions, id: \.self) { Text("\($0) dk").tag($0) }
                }
            }
        } header: {
            Text("Ramazan: iftar sofrası")
        } footer: {
            Text("Ramazan'da iftar vakti seçtiğiniz uygulamalar kilitlenir, aile sofrada birlikte olur. Sizin telefonunuzda ve çocuklarınkinde açılır; yetişkin üyeler kendi telefonlarında katılmayı seçer.")
        }
    }
}

private struct IftarMemberSection: View {
    @EnvironmentObject private var family: FamilyStore
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let familyIftar = family.snapshot.info?.iftarTable ?? IftarTableSettings()
        Section {
            if familyIftar.isEnabled {
                Toggle("Ben de katılıyorum", isOn: Binding(
                    get: { model.iftarTable.isEnabled },
                    set: { family.setIftarOptIn($0) }
                ))
                Text("İftardan \(familyIftar.minutesBefore) dk önce başlar, \(familyIftar.minutesAfter) dk sonra biter.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Aile iftar sofrası kilidini açmadı.").foregroundStyle(.secondary)
            }
        } header: {
            Text("Ramazan: iftar sofrası")
        } footer: {
            if !model.isLockReady {
                Text("Katılmak için önce Ayarlar'dan kendi kilidinizi kurun; kilitlenecek uygulamaları siz seçersiniz.")
            }
        }
    }
}

private struct IftarChildSection: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if model.iftarTable.isEnabled {
            Section("Ramazan: iftar sofrası") {
                Text("Ramazan'da iftardan \(model.iftarTable.minutesBefore) dk önce başlar, \(model.iftarTable.minutesAfter) dk sonra biter.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct HatimLinkSection: View {
    @EnvironmentObject private var family: FamilyStore

    var body: some View {
        Section {
            NavigationLink {
                HatimListView()
            } label: {
                HStack {
                    Label("Aile hatmi", systemImage: "book.closed")
                    Spacer()
                    if let active = family.snapshot.hatims.first(where: { !$0.isComplete }) {
                        Text("\(active.doneCount)/\(Hatim.cuzCount)").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }
}
