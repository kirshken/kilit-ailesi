import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

struct SettingsView: View {
    @Environment(\.kilitTheme) private var theme
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var family: FamilyStore
    @State private var showPicker = false
    @State private var confirmErase = false
    @State private var isErasing = false
    @State private var eraseMessage: String?
    @AppStorage(AgeGate.storageKey) private var ageGate = AgeGate.Result.unknown.rawValue
    @State private var showLocations = false
    @State private var showLockSetup = false
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    var body: some View {
        Form {
            Section("Konum") {
                Button {
                    showLocations = true
                } label: {
                    HStack {
                        Label(model.location.name, systemImage: "mappin.circle.fill")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("Değiştir").foregroundStyle(.secondary)
                    }
                }
            }

            CalculationSettingsSection()

            NotificationSettingsSection()

            MealSettingsSection()

            Section("Görünüm") {
                Picker("Tema", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                PalettePicker(choice: $model.themeChoice)
            }

            if AppConfig.familyFeatureEnabled {
                Section {
                    NavigationLink {
                        FamilyView()
                    } label: {
                        Label(family.membership == nil ? "Aile modu" : family.familyName, systemImage: "person.2.fill")
                    }
                } header: {
                    Text("Aile")
                } footer: {
                    Text("Aile hatmi, Ramazan'da iftar sofrası kilidi ve 13-17 yaş çocuğunuzun namaz kilidini yönetme. Apple'ın iCloud paylaşımıyla çalışır; hesap açılmaz.")
                }
            }

            if AppConfig.lockFeatureEnabled {
            Section {
                if model.isAuthorized {
                    Label("Ekran Süresi izni verildi", systemImage: "checkmark.shield.fill")
                    if family.canChangeSelection {
                        Button(model.hasSelection ? "Kilitlenecek uygulamaları değiştir" : "Kilitlenecek uygulamaları seç") {
                            showPicker = true
                        }
                    }
                } else {
                    Button {
                        showLockSetup = true
                    } label: {
                        Label("Kilidi kur", systemImage: "lock.fill")
                    }
                }
            } header: {
                Text("Kilit")
            } footer: {
                if !model.isAuthorized {
                    Text("Vakitler kilit olmadan da çalışır. Kilit için Apple'ın Ekran Süresi izni gerekir; önce ne yapacağımızı kısaca anlatıyoruz.")
                }
            }

            if model.isManagedByParent {
                Section {
                    Label("Kilit zamanlarını ebeveyniniz belirliyor", systemImage: "person.badge.shield.checkmark")
                    if let plan = AppConfig.makeState().appliedChildPlan { PlanSummary(settings: plan.settings) }
                }
            } else {
            Section("Kilitlenecek vakitler") {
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
                LockTimingPicker(delayMinutes: $model.settings.delayMinutes,
                                 maxLockMinutes: $model.settings.maxLockMinutes)
                Toggle("Katı mod (günde 1 acil açma, 30 sn bekleme)", isOn: $model.settings.strictMode)
            } header: {
                Text("Kilit zamanı")
            }

            Section {
                Button("24 saat duraklat (özel hal, yolculuk, hastalık)") { model.pause(hours: 24) }
                Button("3 gün duraklat") { model.pause(hours: 72) }
            }
            }
            }

            Section {
                Button(role: .destructive) {
                    confirmErase = true
                } label: {
                    if isErasing {
                        HStack { ProgressView(); Text("Siliniyor…") }
                    } else {
                        Text("Verilerimi sil")
                    }
                }
                .disabled(isErasing)
                if let eraseMessage {
                    Text(eraseMessage).font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("Verileriniz")
            } footer: {
                Text("Hesap yok; bütün bilgileriniz bu telefonda. Silince namaz takibi, kaza ve zikir sayıları, ayarlar, indirilen mealler ve widget bilgisi silinir, kilitler kaldırılır ve Ekran Süresi izni geri alınır. Aile modundaysanız iCloud'daki aile kayıtlarınız da silinir.")
            }

            Section {
                EmptyView()
            } footer: {
                Text("Vakitler Diyanet'in hesap yöntemiyle telefonda hesaplanır; internet gerekmez. Diyanet'in yayınladığı vakitlerle en fazla 1 dakika fark olabilir.")
            }
        }
        .navigationTitle("Ayarlar")
        .scrollContentBackground(.hidden)
        .background(theme.background.ignoresSafeArea())
        .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
        .sheet(isPresented: $showLocations) { LocationPickerView() }
        .sheet(isPresented: $showLockSetup) { LockSetupView() }
        .confirmationDialog("Bütün verileriniz silinsin mi?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Verilerimi sil", role: .destructive) { Task { await eraseAll() } }
        } message: {
            Text(family.role == .organizer
                 ? "Bu geri alınamaz. Kurduğunuz aile de kapanır: davet, çocuk planları ve hatimler iCloud'dan silinir."
                 : "Bu geri alınamaz. Uygulama ilk açılıştaki hâline döner.")
        }
    }

    /// Önce iCloud'daki aile kayıtları (internet gerekir), sonra telefondaki her şey.
    private func eraseAll() async {
        isErasing = true
        defer { isErasing = false }
        var notes: [String] = []
        if let error = await family.eraseCloudData() {
            notes.append("iCloud'daki aile kayıtları silinemedi: \(error) İnternete bağlanınca Aile ekranından ayrılabilirsiniz.")
        }
        let revoked = await model.eraseLocalData()
        if !revoked {
            notes.append("Ekran Süresi izni geri alınamadı. iPhone Ayarlar > Ekran Süresi'nden kaldırabilirsiniz.")
        }
        appearance = Appearance.system.rawValue
        ageGate = AgeGate.Result.unknown.rawValue
        eraseMessage = notes.isEmpty ? nil : notes.joined(separator: " ")
    }
}

/// Saat uygulamasındaki gibi kaydırmalı iki tekerlek ve üstünde kilidin ne zaman
/// başlayıp bittiğini gösteren küçük bir zaman çizgisi.
struct LockTimingPicker: View {
    @Binding var delayMinutes: Int
    @Binding var maxLockMinutes: Int
    @Environment(\.kilitTheme) private var theme

    @State private var showManualEntry = false

    /// Elle girilen ara değerler (ör. 7 dk) de tekerlekte görünsün diye listeye eklenir.
    private var delayOptions: [Int] {
        Set(stride(from: LockSettings.delayRange.lowerBound, through: 30, by: 5)).union([delayMinutes]).sorted()
    }

    private var durationOptions: [Int] {
        let shortest = LockSettings.minimumDuration(delay: delayMinutes)
        return Set(stride(from: 15, through: max(120, shortest + 60), by: 5)).filter { $0 >= shortest }.union([maxLockMinutes]).sorted()
    }

    /// Başlangıç öne alınınca süre, kilit vakit girdikten sonra da sürecek kadar uzatılır.
    private var delaySelection: Binding<Int> {
        Binding(get: { delayMinutes }, set: { newValue in
            let shortest = LockSettings.minimumDuration(delay: newValue)
            if maxLockMinutes < shortest { maxLockMinutes = shortest }
            delayMinutes = newValue
        })
    }

    var body: some View {
        VStack(spacing: Spacing.m) {
            timeline

            HStack(spacing: 0) {
                wheel(title: "Başlangıç", selection: delaySelection, options: delayOptions) { m in
                    m == 0 ? "Vakitle" : m < 0 ? "\(-m) dk önce" : "\(m) dk sonra"
                }
                Divider().frame(height: 120)
                wheel(title: "Süre", selection: $maxLockMinutes, options: durationOptions) { m in
                    "\(m) dk"
                }
            }

            Button {
                showManualEntry = true
            } label: {
                Label("Süreyi elle gir", systemImage: "keyboard")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, Spacing.xs)
        .sheet(isPresented: $showManualEntry) {
            ManualTimingView(delayMinutes: $delayMinutes, maxLockMinutes: $maxLockMinutes)
        }
    }

    private var timeline: some View {
        // Çizgi, vakit ile kilit başlangıcından hangisi önceyse oradan başlar.
        let origin = min(0, delayMinutes)
        let total = Double(max(1, delayMinutes + maxLockMinutes - origin))
        let delayRatio = Double(delayMinutes - origin) / total
        let vakitRatio = Double(-origin) / total
        return VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill))
                    Capsule()
                        .fill(theme.accent)
                        .frame(width: max(8, w * (1 - delayRatio)))
                        .offset(x: w * delayRatio)
                    Image(systemName: "lock.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(theme.card)
                        .offset(x: w * delayRatio + 8)
                    if delayMinutes < 0 {
                        Rectangle()
                            .fill(theme.card)
                            .frame(width: 2)
                            .offset(x: w * vakitRatio)
                    }
                }
            }
            .frame(height: 22)
            HStack {
                Text(delayMinutes < 0 ? "Vakitten \(-delayMinutes) dk önce" : "Vakit girer")
                Spacer()
                Text("Kilit \(maxLockMinutes) dk sürer")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .animation(.easeInOut(duration: 0.2), value: delayMinutes)
        .animation(.easeInOut(duration: 0.2), value: maxLockMinutes)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(delayMinutes == 0
            ? "Kilit vakit girince başlar, \(maxLockMinutes) dakika sürer"
            : "Kilit vakitten \(abs(delayMinutes)) dakika \(delayMinutes < 0 ? "önce" : "sonra") başlar, \(maxLockMinutes) dakika sürer")
    }

    private func wheel(title: String, selection: Binding<Int>, options: [Int], label: @escaping (Int) -> String) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Picker(title, selection: selection) {
                ForEach(options, id: \.self) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(height: 120)
            .clipped()
        }
        .frame(maxWidth: .infinity)
    }
}

/// Başlangıç ve bitişin dakika olarak elle girildiği pencere. İkisi de vakte göredir;
/// değerler ancak geçerliyken "Kaydet" ile uygulanır.
struct ManualTimingView: View {
    @Binding var delayMinutes: Int
    @Binding var maxLockMinutes: Int
    @Environment(\.dismiss) private var dismiss

    @State private var startsBefore: Bool
    @State private var startText: String
    @State private var endText: String

    init(delayMinutes: Binding<Int>, maxLockMinutes: Binding<Int>) {
        _delayMinutes = delayMinutes
        _maxLockMinutes = maxLockMinutes
        let delay = delayMinutes.wrappedValue
        _startsBefore = State(initialValue: delay < 0)
        _startText = State(initialValue: delay == 0 ? "" : String(abs(delay)))
        _endText = State(initialValue: String(delay + maxLockMinutes.wrappedValue))
    }

    /// Boş başlangıç alanı 0 sayılır: kilit vakitle başlar.
    private var delay: Int? { (startText.isEmpty ? 0 : Int(startText)).map { startsBefore ? -$0 : $0 } }
    private var end: Int? { Int(endText) }

    private var problem: String? {
        guard let delay, let end else { return "Bitiş için dakika girin." }
        guard LockSettings.delayRange.contains(delay) else {
            return "Başlangıç vakitten en fazla \(-LockSettings.delayRange.lowerBound) dk önce, \(LockSettings.delayRange.upperBound) dk sonra olabilir."
        }
        guard end <= LockSettings.latestEndMinutes else {
            return "Bitiş vakitten en fazla \(LockSettings.latestEndMinutes) dk sonra olabilir."
        }
        let earliestEnd = delay + LockSettings.minimumDuration(delay: delay)
        guard end >= earliestEnd else { return "Bu başlangıç için bitiş en az \(earliestEnd) dk olmalı." }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Başlangıç") {
                    Picker("Başlangıç", selection: $startsBefore) {
                        Text("Vakitten önce").tag(true)
                        Text("Vakitten sonra").tag(false)
                    }
                    .pickerStyle(.segmented)
                    minuteField("Kaç dakika", text: $startText)
                }
                Section {
                    minuteField("Vakitten sonra", text: $endText)
                } header: {
                    Text("Bitiş")
                } footer: {
                    if let problem {
                        Text(problem).foregroundStyle(.red)
                    } else if let delay, let end {
                        Text("Kilit toplam \(end - delay) dk sürer. Vakit daha erken çıkarsa ya da sonraki kilit başlarsa o anda biter.")
                    }
                }
            }
            .navigationTitle("Kilit zamanı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        guard problem == nil, let delay, let end else { return }
                        maxLockMinutes = end - delay
                        delayMinutes = delay
                        dismiss()
                    }
                    .disabled(problem != nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func minuteField(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
                .accessibilityLabel("\(title), dakika")
            Text("dk").foregroundStyle(.secondary)
        }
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
            swatch(title: "Kendi rengim", palette: choice.custom, selected: choice.preset == nil, symbol: "paintbrush.fill") {
                choice.preset = nil
            }
        }
        .padding(.vertical, Spacing.s)

        if choice.preset == nil {
            ColorPicker("Vurgu rengi", selection: color(\.accent), supportsOpacity: false)
            ColorPicker("Zemin tonu", selection: color(\.tint), supportsOpacity: false)
            ColorPicker("Güneş rengi", selection: color(\.sun), supportsOpacity: false)
            Text("Yazılar okunaklı kalsın diye renkler açık ve koyu temaya göre biraz ayarlanır.")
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
        .accessibilityLabel("\(title) paleti")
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
