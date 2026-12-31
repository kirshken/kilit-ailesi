import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

/// Ayarlar: her satır bir konuyu ve şu anki değerini gösterir, dokununca ayrıntısı açılır.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var family: FamilyStore
    @EnvironmentObject private var quran: QuranStore
    @State private var showLocations = false
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("Ayarlar"))
                    .font(.sky(44, .heavy, relativeTo: .largeTitle))
                    .tracking(-1.5)
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 22)
                    .padding(.bottom, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Sky.night)
                Button { showLocations = true } label: { row(.gunes, L("Konum"), model.location.name) }
                link(.gunes, L("Vakit hesabı"), model.calculation.effectiveMethod(for: model.location).title) {
                    CalculationSettingsSection()
                }
                link(.ogle, L("Vakit bildirimleri"), notificationText) { NotificationSettingsSection() }
                link(.ogle, L("Görünüm"), (Appearance(rawValue: appearance) ?? .system).title) {
                    Section { AppearancePicker() }
                    Section(L("Renkler")) { PalettePicker(choice: $model.themeChoice) }
                }
                link(.ikindi, L("Meal ve ses"), quran.selectedPack?.name ?? L("Yalnızca Arapça")) {
                    MealSettingsSection()
                    RecitationSettingsSection()
                }
                if AppConfig.lockFeatureEnabled {
                    link(.aksam, L("Kilit"), model.isLockReady ? model.settings.rangeText : L("Kilit henüz kurulmadı. Vakitler kilit olmadan da çalışır.")) {
                        LockSettingsSections()
                    }
                }
                if AppConfig.familyFeatureEnabled {
                    NavigationLink { FamilyView() } label: {
                        row(.aksam, family.membership == nil ? L("Aile modu") : family.familyName,
                            L("Aile hatmi, iftar sofrası kilidi ve çocuğunuzun namaz kilidi."))
                    }
                }
                NavigationLink { DataSettingsPage() } label: {
                    row(.yatsi, L("Verileriniz"), L("Hesap yok; bütün bilgileriniz bu telefonda."))
                }
                link(.yatsi, L("Hakkında"), L("Sürüm \(version)")) { AboutSections() }
            }
            .buttonStyle(.plain)
        }
        .overlay(alignment: .top) { Sky.night.ignoresSafeArea(edges: .top).frame(height: 0) }
        .background(Sky.paper.ignoresSafeArea())
        .navigationTitle(L("Ayarlar"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text(verbatim: "") } }
        .toolbarBackground(Sky.night, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await quran.refreshCatalog() }
        .sheet(isPresented: $showLocations) { LocationPickerView() }
    }

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    private var notificationText: String {
        let on = KilitCoreSlots.all.filter { model.notificationSettings[$0].minutesBefore != nil }.map(\.title)
        return on.isEmpty ? L("Kapalı") : on.joined(separator: ", ")
    }

    /// Satırın başındaki şerit, konunun gök rengidir.
    private func row(_ slot: TimeSlot, _ title: String, _ value: String) -> some View {
        SkyRow(title: title) { Text(value) }
            .overlay(alignment: .leading) { Rectangle().fill(slot == .yatsi ? Sky.nightMark : slot.color).frame(width: 8) }
    }

    private func link<Content: View>(_ slot: TimeSlot, _ title: String, _ value: String,
                                     @ViewBuilder content: @escaping () -> Content) -> some View {
        NavigationLink { SettingsPage(title: title, content: content) } label: { row(slot, title, value) }
    }
}

/// Ayar ayrıntısı: kartsız düz liste.
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        List {
            Group { content() }
                .listRowBackground(Sky.paper)
                .listRowSeparatorTint(Sky.line)
        }
        .listStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Sky.paper.ignoresSafeArea())
        .font(.sky(17))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Kilidin bütün ayarları.
struct LockSettingsSections: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var family: FamilyStore
    @State private var showPicker = false
    @State private var showLockSetup = false

    var body: some View {
        Group {
            Section {
                if model.isAuthorized {
                    Label(L("Ekran Süresi izni verildi"), systemImage: "checkmark.shield.fill")
                    if family.canChangeSelection {
                        Button(model.hasSelection ? L("Kilitlenecek uygulamaları değiştir") : L("Kilitlenecek uygulamaları seç")) {
                            showPicker = true
                        }
                    }
                } else {
                    Button {
                        showLockSetup = true
                    } label: {
                        Label(L("Kilidi kur"), systemImage: "lock.fill")
                    }
                }
            } header: {
                Text(L("Kilit"))
            } footer: {
                if !model.isAuthorized {
                    Text(L("Vakitler kilit olmadan da çalışır. Kilit için Apple'ın Ekran Süresi izni gerekir; önce ne yapacağımızı kısaca anlatıyoruz."))
                }
            }

            if model.isManagedByParent {
                Section {
                    Label(L("Kilit zamanlarını ebeveyniniz belirliyor"), systemImage: "person.badge.shield.checkmark")
                    if let plan = AppConfig.makeState().appliedChildPlan { PlanSummary(settings: plan.settings) }
                }
            } else {
            Section(L("Kilitlenecek vakitler")) {
                ForEach(Prayer.allCases, id: \.self) { prayer in
                    Toggle(prayer.displayName, isOn: Binding(
                        get: { model.settings.enabledPrayers.contains(prayer) },
                        set: { on in
                            if on { model.settings.enabledPrayers.insert(prayer) }
                            else { model.settings.enabledPrayers.remove(prayer) }
                        }
                    ))
                }
            }

            Section {
                LockRangePicker(settings: $model.settings, next: model.upcomingLocks().first)
            } header: {
                Text(L("Kilit aralığı"))
            }

            Section {
                Toggle(L("Katı mod"), isOn: $model.settings.strictMode)
            } footer: {
                Text(L("Günde 1 acil açma, 30 saniye bekleme."))
            }

            Section {
                Button(L("24 saat duraklat (özel hal, yolculuk, hastalık)")) { model.pause(hours: 24) }
                Button(L("3 gün duraklat")) { model.pause(hours: 72) }
            }
            }
        }
        .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
        .sheet(isPresented: $showLockSetup) { LockSetupView() }
    }
}

/// Uygulama, kaynaklar ve koşullar.
private struct AboutSections: View {
    var body: some View {
        Section {
            Link(L("Gizlilik politikası"), destination: LegalLinks.privacy)
            Link(L("Kullanım koşulları"), destination: LegalLinks.terms)
        }
        Section {
            EmptyView()
        } footer: {
            Text(L("Vakitler Diyanet'in hesap yöntemiyle telefonda hesaplanır; internet gerekmez. Diyanet'in yayınladığı vakitlerle en fazla 1 dakika fark olabilir."))
        }
    }
}

/// Verileri silme.
private struct DataSettingsPage: View {
    @EnvironmentObject private var recitation: RecitationPlayer
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var family: FamilyStore
    @State private var confirmErase = false
    @State private var isErasing = false
    @State private var eraseMessage: String?
    @AppStorage(AgeGate.storageKey) private var ageGate = AgeGate.Result.unknown.rawValue
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    var body: some View {
        SettingsPage(title: L("Verileriniz")) {
            Section {
                Button(role: .destructive) {
                    confirmErase = true
                } label: {
                    if isErasing {
                        HStack { ProgressView(); Text(L("Siliniyor…")) }
                    } else {
                        Text(L("Verilerimi sil"))
                    }
                }
                .disabled(isErasing)
                if let eraseMessage {
                    Text(eraseMessage).font(.footnote).foregroundStyle(.secondary)
                }
            } footer: {
                Text(L("Hesap yok; bütün bilgileriniz bu telefonda. Silince namaz takibi, kaza ve zikir sayıları, ayarlar, indirilen mealler ve widget bilgisi silinir, kilitler kaldırılır ve Ekran Süresi izni geri alınır. Aile modundaysanız iCloud'daki aile kayıtlarınız da silinir."))
            }
        }
        .confirmationDialog(L("Bütün verileriniz silinsin mi?"), isPresented: $confirmErase, titleVisibility: .visible) {
            Button(L("Verilerimi sil"), role: .destructive) { Task { await eraseAll() } }
        } message: {
            Text(family.role == .organizer
                 ? L("Bu geri alınamaz. Kurduğunuz aile de kapanır: davet, çocuk planları ve hatimler iCloud'dan silinir.")
                 : L("Bu geri alınamaz. Uygulama ilk açılıştaki hâline döner."))
        }
    }

    /// Önce iCloud'daki aile kayıtları (internet gerekir), sonra telefondaki her şey.
    private func eraseAll() async {
        isErasing = true
        defer { isErasing = false }
        var notes: [String] = []
        if let error = await family.eraseCloudData() {
            notes.append(L("iCloud'daki aile kayıtları silinemedi: \(error) İnternete bağlanınca Aile ekranından ayrılabilirsiniz."))
        }
        let revoked = await model.eraseLocalData()
        if !revoked {
            notes.append(L("Ekran Süresi izni geri alınamadı. iPhone Ayarlar > Ekran Süresi'nden kaldırabilirsiniz."))
        }
        recitation.erase()
        appearance = Appearance.system.rawValue
        ageGate = AgeGate.Result.unknown.rawValue
        eraseMessage = notes.isEmpty ? nil : notes.joined(separator: " ")
    }
}

/// Kilit aralığı: vakitten kaç dakika önce başlayıp kaç dakika sonra biteceği.
struct LockRangePicker: View {
    @Binding var settings: LockSettings
    /// Bu ayarla gerçekten uygulanacak sıradaki kilit.
    let next: LockWindow?
    @Environment(\.kilitTheme) private var theme

    var body: some View {
        VStack(spacing: Spacing.s) {
            HStack(spacing: 0) {
                wheel(L("Vakitten önce"), value: settings.minutesBefore, choices: LockSettings.beforeChoices) {
                    settings.setRange(before: $0, after: settings.minutesAfter)
                }
                wheel(L("Vakitten sonra"), value: settings.minutesAfter, choices: LockSettings.afterChoices) {
                    settings.setRange(before: settings.minutesBefore, after: $0)
                }
            }
            if let next {
                HStack {
                    Label(next.prayer.displayName, systemImage: "lock.fill")
                    Spacer()
                    Text(AppLanguage.timeRange(clock(next.start), clock(next.end))).monospacedDigit()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.accent)
                .padding(Spacing.m)
                .background(theme.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L("Sıradaki kilit \(next.prayer.displayName), \(clock(next.start)) ile \(clock(next.end)) arası"))
            }
        }
        .padding(.vertical, Spacing.xs)
    }

    private func wheel(_ title: String, value: Int, choices: [Int], set: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.subheadline.weight(.semibold))
            Picker(title, selection: Binding(get: { value }, set: set)) {
                // Daha önce girilmiş ara değer de listede görünsün.
                ForEach(Set(choices).union([value]).sorted(), id: \.self) { Text(L("\($0) dk")).tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(height: 120)
            .clipped()
        }
        .frame(maxWidth: .infinity)
    }

    private func clock(_ date: Date) -> String {
        let c = AppConfig.calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

/// Beş hazır palet ve kişinin kendi paleti. Seçim anında bütün uygulamaya uygulanır.
struct PalettePicker: View {
    @Binding var choice: ThemeChoice
    @Environment(\.colorScheme) private var scheme
    @Environment(\.kilitTheme) private var theme

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.s), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: Spacing.m) {
            ForEach(ThemeChoice.Preset.allCases, id: \.self) { preset in
                swatch(title: preset.title, palette: preset.palette, selected: choice.preset == preset) {
                    choice.preset = preset
                }
            }
            swatch(title: L("Kendi rengim"), palette: choice.custom, selected: choice.preset == nil, symbol: "paintbrush.fill") {
                choice.preset = nil
            }
        }
        .padding(.vertical, Spacing.s)

        if choice.preset == nil {
            ColorPicker(L("Vurgu rengi"), selection: color(\.accent), supportsOpacity: false)
            ColorPicker(L("Zemin tonu"), selection: color(\.tint), supportsOpacity: false)
            ColorPicker(L("Güneş rengi"), selection: color(\.sun), supportsOpacity: false)
            Text(L("Yazılar okunaklı kalsın diye renkler açık ve koyu temaya göre biraz ayarlanır."))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func swatch(title: String, palette: ThemePalette, selected: Bool, symbol: String? = nil,
                        action: @escaping () -> Void) -> some View {
        let shades = palette.shades(dark: scheme == .dark)
        return Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle().fill(Color(shades.background))
                    Circle().fill(Color(shades.accent)).padding(9)
                    if let icon = selected ? "checkmark" : symbol {
                        Image(systemName: icon)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color(shades.card))
                    }
                }
                .frame(width: 52, height: 52)
                .overlay(Circle().stroke(selected ? theme.accent : theme.track, lineWidth: selected ? 2.5 : 1))
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(Color(shades.sun)).frame(width: 13, height: 13)
                }
                Text(title)
                    .font(.caption.weight(selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("\(title) paleti"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func color(_ key: WritableKeyPath<ThemePalette, RGB>) -> Binding<Color> {
        Binding(get: { Color(choice.custom[keyPath: key]) },
                set: { choice.custom[keyPath: key] = RGB($0) })
    }
}

private extension Color {
    init(_ rgb: RGB) { self.init(red: rgb.red, green: rgb.green, blue: rgb.blue) }
}

private extension RGB {
    init(_ color: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(Double(r), Double(g), Double(b))
    }
}
