import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

/// Aile ekranı. Aile kurmak, davet etmek, çocuğun kilidini yönetmek, iftar sofrası ve hatim.
/// Veri Apple'ın iCloud paylaşımıyla taşınır; hesap açılmaz, geliştiricinin sunucusu yoktur.
struct FamilyView: View {
    @EnvironmentObject private var family: FamilyStore
    @State private var confirmLeave = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                banner
                if let error = family.errorMessage {
                    SkySection { Label(error, systemImage: "exclamationmark.icloud") }
                }
                switch (family.membership, family.role) {
                case (.none, _): FamilyIntroSections()
                case (.some(_), .none): JoinFamilySections()
                case (.some(_), .organizer?): organizerSections
                case (.some(_), .member?):
                    HatimLinkSection()
                    IftarMemberSection()
                case (.some(_), .child?): ChildSections()
                }
                if family.membership != nil, !family.needsJoinSetup { leaveSection }
            }
            .padding(.bottom, Spacing.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .skyPage(L("Aile modu"), color: Sky.dawn)
        .disabled(family.isBusy)
        .overlay { if family.isBusy { ProgressView() } }
        .refreshable { await family.refresh() }
        .task { await family.refresh() }
        .confirmationDialog(family.role == .organizer ? L("Aile kapatılsın mı?") : L("Aileden ayrılınsın mı?"),
                            isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(family.role == .organizer ? L("Aileyi kapat") : L("Ayrıl"), role: .destructive) {
                Task { await family.leave() }
            }
        }
    }

    private var banner: some View {
        SkyBanner(color: Sky.dawn) {
            switch (family.membership, family.role) {
            case (.none, _):
                name(L("Birlikte"))
                Text(L("Ailenizle hatim okuyun, Ramazan'da iftar sofrasında telefonlar kilitlensin."))
            case (.some(_), .none):
                name(family.familyName)
                Text(L("Bu aileye davet edildiniz."))
            case (.some(_), .organizer?):
                name(family.familyName)
            case (.some(_), .member?):
                name(family.familyName)
                Text(L("\(family.myName) olarak katıldınız."))
            case (.some(_), .child?):
                name(family.familyName)
                Text(L("\(family.myName) olarak katıldınız. Kilit zamanlarını ebeveyniniz belirler."))
            }
        }
    }

    private func name(_ text: String) -> some View {
        Text(text)
            .font(.sky(40, .heavy, relativeTo: .largeTitle))
            .tracking(-1)
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Kurucu

    @ViewBuilder private var organizerSections: some View {
        SkySection(title: L("Aile üyeleri"),
                   note: L("Davet bağlantısını Mesajlar ya da Mail ile gönderin. Katılmak için Vakit Geldi'nin yüklü olması ve iCloud'a giriş yapılmış olması yeterli.")) {
            ForEach(family.snapshot.members) { member in
                HStack(alignment: .firstTextBaseline) {
                    Text(member.name).font(.sky(19, .bold, relativeTo: .title3))
                    Spacer()
                    Text(member.role.displayName).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            IntroButton(L("Aileye davet et"), .gunes) { Task { await family.presentInvite() } }
        }
        HatimLinkSection()
        ChildrenSection()
        IftarFamilySection()
    }

    private var leaveSection: some View {
        SkySection(note: family.role == .organizer
                   ? L("Aile kapatılınca davet, çocuk planları ve hatimler iCloud'dan silinir. Çocukların telefonundaki kilit ayarları son hâliyle kalır.")
                   : L("Ayrılınca adınız aile listesinden çıkar, okumadığınız cüzler boşa düşer.")) {
            Button(role: .destructive) { confirmLeave = true } label: {
                Text(family.role == .organizer ? L("Aileyi kapat") : L("Aileden ayrıl"))
                    .font(.sky(17, .bold))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
        }
    }
}

/// Köşeli, düz yazı alanı.
struct SkyField: View {
    let title: String
    @Binding var text: String

    init(_ title: String, text: Binding<String>) {
        self.title = title
        _text = text
    }

    var body: some View {
        TextField(title, text: $text)
            .font(.sky(18, .semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(Color.secondary.opacity(0.1))
            .overlay(alignment: .bottom) { Rectangle().fill(Color.primary).frame(height: 2) }
    }
}

// MARK: - Aile yokken

private struct FamilyIntroSections: View {
    @EnvironmentObject private var family: FamilyStore
    @State private var familyName = ""
    @State private var myName = ""

    var body: some View {
        IntroPoint(title: L("13-17 yaş çocuklar için"),
                   text: L("Çocuğunuzun namaz kilidini kendi telefonunuzdan ayarlayın. Apple Aile Paylaşımı'nda çocuk hesabı gerekir."))
        IntroPoint(title: L("Hesap yok, sunucu yok"),
                   text: L("Aile bilgisi Apple'ın iCloud paylaşımıyla yalnız aile üyeleri arasında taşınır. Biz göremeyiz."))
        SkySection(title: L("Aile kur"),
                   note: L("Davet aldıysanız aileyi kurmayın; davet bağlantısına dokunmanız yeterli.")) {
            SkyField(L("Ailenin adı (ör. Tekin ailesi)"), text: $familyName)
            SkyField(L("Ailedeki adınız (ör. Babam)"), text: $myName)
            IntroButton(L("Aileyi kur"), .gunes) {
                Task { await family.createFamily(name: familyName, myName: myName) }
            }
            .disabled(familyName.trimmingCharacters(in: .whitespaces).isEmpty || myName.trimmingCharacters(in: .whitespaces).isEmpty)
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
        SkySection(title: L("Bu telefon kimin?"),
                   note: isChild
                   ? L("Çocuk telefonunda kilit zamanlarını ebeveyn belirler. Kurulumda ebeveynin bu telefonda kendi Apple hesabıyla onay vermesi gerekir.")
                   : L("Yetişkinler hatme ve isterlerse iftar sofrası kilidine katılır. Kendi kilit ayarlarınız sizde kalır.")) {
            HStack(spacing: Spacing.s) {
                SkyButton(L("Yetişkin"), on: !isChild) { isChild = false }
                SkyButton(L("Çocuk (13-17)"), on: isChild) { isChild = true }
            }
            if isChild {
                if family.openChildSlots.isEmpty {
                    Text(L("Ebeveyniniz henüz çocuk eklemedi. Ebeveyninizden Aile ekranında \u{201C}Çocuk ekle\u{201D}ye dokunmasını isteyin, sonra bu ekranı aşağı çekerek yenileyin."))
                } else {
                    HStack {
                        Text(L("Ben"))
                        Spacer()
                        Picker(L("Ben"), selection: $childSlot) {
                            Text(L("Seçin")).tag(ChildLockPlan?.none)
                            ForEach(family.openChildSlots) { Text($0.name).tag(ChildLockPlan?.some($0)) }
                        }
                        .tint(.primary)
                        .fixedSize()
                    }
                }
            }
        }
        SkySection {
            SkyField(L("Ailedeki adınız"), text: $name)
            IntroButton(L("Katıl"), .gunes) {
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
        SkySection(title: L("Kilit kurulumu"),
                   note: L("Onayı ebeveyniniz bu telefonda kendi Apple hesabıyla verir. Onaydan sonra kilit izni ve uygulama ebeveyn onayı olmadan kaldırılamaz. Hangi uygulamaları seçtiğiniz bu telefondan çıkmaz; ebeveyniniz yalnızca kilidin kurulduğunu görür.")) {
            if approved {
                Label(L("Ebeveyn onayı verildi"), systemImage: "checkmark")
                if model.hasSelection {
                    Label(L("Kilitlenecek uygulamalar seçildi"), systemImage: "checkmark")
                }
                if family.canChangeSelection {
                    if model.hasSelection {
                        SkyButton(L("Kilitlenecek uygulamaları değiştir")) { showPicker = true }
                    } else {
                        IntroButton(L("Kilitlenecek uygulamaları seç"), .gunes) { showPicker = true }
                    }
                }
            } else {
                IntroButton(L("Ebeveyn onayını iste"), .gunes) { Task { await family.approveChildLock() } }
            }
        }
        .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
        if let plan = AppConfig.makeState().appliedChildPlan {
            SkySection(title: L("Ebeveyninizin belirlediği kilit")) { PlanSummary(settings: plan.settings) }
        }
        HatimLinkSection()
        if model.iftarTable.isEnabled {
            SkySection(title: L("Ramazan: iftar sofrası")) {
                Text(L("Ramazan'da iftardan \(model.iftarTable.minutesBefore) dk önce başlar, \(model.iftarTable.minutesAfter) dk sonra biter."))
            }
        }
    }
}

struct PlanSummary: View {
    let settings: LockSettings

    var body: some View {
        let prayers = Prayer.allCases.filter { settings.enabledPrayers.contains($0) }.map(\.displayName)
        VStack(alignment: .leading, spacing: Spacing.lines(4)) {
            Text(prayers.isEmpty ? L("Kilitli vakit yok") : prayers.joined(separator: ", "))
            Text(settings.withinLimits.rangeText).font(.sky(15, relativeTo: .subheadline)).foregroundStyle(.secondary)
            if settings.strictMode { Text(L("Katı mod açık")).font(.sky(15, relativeTo: .subheadline)).foregroundStyle(.secondary) }
            if let until = settings.pausedUntil, until > Date() {
                Text(L("Duraklatıldı: \(until.formatted(date: .abbreviated, time: .shortened)) tarihine kadar"))
                    .font(.sky(15, relativeTo: .subheadline)).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Ebeveyn: çocuklar

private struct ChildrenSection: View {
    @EnvironmentObject private var family: FamilyStore
    @State private var newChildName = ""
    @State private var showAdd = false

    var body: some View {
        VStack(spacing: 0) {
            SectionLabel(L("Çocuklar (13-17 yaş)"))
                .padding(.horizontal, 22)
                .padding(.top, 20)
                .padding(.bottom, family.snapshot.childPlans.isEmpty ? 0 : 2)
            ForEach(family.snapshot.childPlans) { plan in
                NavigationLink {
                    ChildPlanEditor(plan: plan)
                } label: {
                    SkyRow(title: plan.name) { Text(status(for: plan)) }
                }
                .buttonStyle(.plain)
            }
            SkySection(note: L("Çocuğu ekleyin, sonra daveti onun telefonuna gönderin. Çocuk davete katılırken adını seçer; ilk kurulumda onun telefonunda kendi Apple hesabınızla onay verirsiniz.")) {
                SkyButton(L("Çocuk ekle")) { showAdd = true }
            }
        }
        .alert(L("Çocuk ekle"), isPresented: $showAdd) {
            TextField(L("Adı"), text: $newChildName)
            Button(L("Ekle")) {
                let name = newChildName
                newChildName = ""
                Task { _ = await family.addChild(name: name) }
            }
            Button(L("Vazgeç"), role: .cancel) { newChildName = "" }
        }
    }

    private func status(for plan: ChildLockPlan) -> String {
        guard let member = family.member(forChild: plan.childKey) else { return L("Henüz katılmadı") }
        return member.lockReady ? L("Kilit kurulu") : L("Katıldı, kilit kurulumu bekleniyor")
    }
}

/// Ebeveynin çocuk için kilit zamanlarını ayarladığı ekran. Kaydedince çocuğun telefonuna iCloud ile gider.
struct ChildPlanEditor: View {
    @EnvironmentObject private var family: FamilyStore
    @Environment(\.dismiss) private var dismiss
    @State private var plan: ChildLockPlan
    @State private var confirmRemove = false

    init(plan: ChildLockPlan) {
        var plan = plan
        plan.settings = plan.settings.withinLimits
        _plan = State(initialValue: plan)
    }

    var body: some View {
        SettingsPage(title: plan.name) {
            Section(L("Kilitlenecek vakitler")) {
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
            Section(L("Kilit aralığı")) {
                // Çocuk başka şehirde olabilir; burada saat gösterilmez.
                LockRangePicker(settings: $plan.settings, next: nil)
            }
            Section {
                Toggle(L("Katı mod"), isOn: $plan.settings.strictMode)
            } footer: {
                Text(L("Günde 1 acil açma, 30 saniye bekleme."))
            }
            Section {
                if let until = plan.settings.pausedUntil, until > Date() {
                    Text(L("Duraklatıldı: \(until.formatted(date: .abbreviated, time: .shortened)) tarihine kadar"))
                    Button(L("Şimdi devam et")) { plan.settings.pausedUntil = nil }
                } else {
                    Button(L("24 saat duraklat")) { plan.settings.pausedUntil = Date().addingTimeInterval(24 * 3600) }
                    Button(L("3 gün duraklat")) { plan.settings.pausedUntil = Date().addingTimeInterval(72 * 3600) }
                }
            } header: {
                Text(L("Duraklat"))
            } footer: {
                Text(L("Özel hal, yolculuk ya da hastalıkta kilitleri buradan duraklatın; çocuğun telefonunda duraklatma yoktur."))
            }
            Section {
                Toggle(L("Çocuk kilitlenecek uygulamaları değiştirebilsin"), isOn: $plan.allowSelectionChange)
            } footer: {
                Text(L("Uygulamalar çocuğun telefonunda seçilir ve oradan çıkmaz. Seçimi birlikte yaptıktan sonra bunu kapatabilirsiniz."))
            }
            Section {
                IntroButton(L("Kaydet ve gönder"), .gunes) {
                    Task {
                        await family.saveChildPlan(plan)
                        if family.errorMessage == nil { dismiss() }
                    }
                }
            } footer: {
                Text(L("Çocuğun telefonu internete bağlıyken birkaç dakika içinde uygulanır."))
            }
            Section {
                Button(L("Çocuğu aileden çıkar"), role: .destructive) { confirmRemove = true }
            }
        }
        .tint(Sky.dawn)
        .disabled(family.isBusy)
        .confirmationDialog(L("\(plan.name) aileden çıkarılsın mı?"), isPresented: $confirmRemove, titleVisibility: .visible) {
            Button(L("Çıkar"), role: .destructive) {
                Task {
                    await family.removeChild(plan)
                    dismiss()
                }
            }
        } message: {
            Text(L("Kilit ayarları çocuğun telefonunda son hâliyle kalır, ama artık siz yönetemezsiniz."))
        }
    }
}

// MARK: - İftar sofrası

private struct IftarFamilySection: View {
    @EnvironmentObject private var family: FamilyStore

    var body: some View {
        let current = family.snapshot.info?.iftarTable ?? IftarTableSettings()
        SkySection(title: L("Ramazan: iftar sofrası"),
                   note: L("Ramazan'da iftar vakti seçtiğiniz uygulamalar kilitlenir, aile sofrada birlikte olur. Sizin telefonunuzda ve çocuklarınkinde açılır; yetişkin üyeler kendi telefonlarında katılmayı seçer.")) {
            Toggle(L("İftar sofrası kilidi"), isOn: Binding(
                get: { current.isEnabled },
                set: { save(IftarTableSettings(isEnabled: $0, minutesBefore: current.minutesBefore, minutesAfter: current.minutesAfter)) }
            ))
            .tint(Sky.dawn)
            if current.isEnabled {
                choice(L("İftardan önce"), value: current.minutesBefore, options: IftarTableSettings.beforeOptions,
                       text: { $0 == 0 ? L("İftarda") : L("\($0) dk önce") }) {
                    save(IftarTableSettings(isEnabled: true, minutesBefore: $0, minutesAfter: current.minutesAfter))
                }
                choice(L("İftardan sonra"), value: current.minutesAfter, options: IftarTableSettings.afterOptions,
                       text: { L("\($0) dk") }) {
                    save(IftarTableSettings(isEnabled: true, minutesBefore: current.minutesBefore, minutesAfter: $0))
                }
            }
        }
    }

    private func save(_ settings: IftarTableSettings) { Task { await family.saveFamilyIftar(settings) } }

    private func choice(_ title: String, value: Int, options: [Int], text: @escaping (Int) -> String,
                        set: @escaping (Int) -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: Binding(get: { value }, set: set)) {
                ForEach(options, id: \.self) { Text(text($0)).tag($0) }
            }
            .tint(.primary)
            .fixedSize()
        }
    }
}

private struct IftarMemberSection: View {
    @EnvironmentObject private var family: FamilyStore
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let familyIftar = family.snapshot.info?.iftarTable ?? IftarTableSettings()
        SkySection(title: L("Ramazan: iftar sofrası"),
                   note: model.isLockReady ? nil
                   : L("Katılmak için önce Ayarlar'dan kendi kilidinizi kurun; kilitlenecek uygulamaları siz seçersiniz.")) {
            if familyIftar.isEnabled {
                Toggle(L("Ben de katılıyorum"), isOn: Binding(
                    get: { model.iftarTable.isEnabled },
                    set: { family.setIftarOptIn($0) }
                ))
                .tint(Sky.dawn)
                Text(L("İftardan \(familyIftar.minutesBefore) dk önce başlar, \(familyIftar.minutesAfter) dk sonra biter."))
                    .foregroundStyle(.secondary)
            } else {
                Text(L("Aile iftar sofrası kilidini açmadı.")).foregroundStyle(.secondary)
            }
        }
    }
}

private struct HatimLinkSection: View {
    @EnvironmentObject private var family: FamilyStore

    var body: some View {
        let active = family.snapshot.hatims.first { !$0.isComplete }
        NavigationLink {
            HatimListView()
        } label: {
            SkyRow(title: L("Aile hatmi")) {
                if let active {
                    Text(active.title)
                    HatimStrip(hatim: active).padding(.top, 4)
                } else {
                    Text(L("Henüz hatim yok. Yeni bir hatim başlatın; cüzleri ailenize dağıtın."))
                }
            }
        }
        .buttonStyle(.plain)
    }
}
