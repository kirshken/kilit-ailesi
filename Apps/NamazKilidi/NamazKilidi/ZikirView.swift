import SwiftUI
import UIKit
import KilitCore
import KilitDesign

/// Zikirmatik: ekranın her yerine dokunup sayılır; 33 taneli tesbih dizisi ilerlemeyi gösterir.
struct ZikirView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmReset = false
    @State private var showEdit = false
    @State private var showAdd = false

    private static let color = TimeSlot.gunes.color
    private static let dark = Color(red: 0.49, green: 0.153, blue: 0.278)

    private var zikir: Zikir { model.zikir.selected }
    private var count: Int { model.zikir.count(zikir.id) }
    private var rounds: Int { model.zikir.rounds[zikir.id] ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            chooser
            Button(action: tap) { counter }
                .buttonStyle(.plain)
                .accessibilityLabel("\(zikir.name), \(count)")
                .accessibilityHint(L("Saymak için dokunun"))
            bottom
        }
        .foregroundStyle(.white)
        .background(Self.color.ignoresSafeArea())
        .statusBarText(.light)
        .navigationTitle(L("Zikir"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Self.color, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(L("Yeni zikir ekle")) { showAdd = true }
                    Button(L("Sayıyı düzenle")) { showEdit = true }
                    Button(L("Sıfırla")) { confirmReset = true }
                    if model.zikir.custom.contains(where: { $0.id == zikir.id }) {
                        Button(L("Bu zikri sil"), role: .destructive) { model.zikir.removeCustom(zikir.id) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .tint(.white)
                .accessibilityLabel(L("Seçenekler"))
            }
        }
        .sheet(isPresented: $showEdit) {
            ZikirCountSheet(zikir: zikir, count: count, rounds: rounds) { model.zikir.set(count: $0, rounds: $1) }
        }
        .sheet(isPresented: $showAdd) { NewZikirSheet { model.zikir.addCustom(name: $0, target: $1) } }
        .confirmationDialog(L("\(zikir.name) sayacı sıfırlansın mı?"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(L("Sıfırla"), role: .destructive) { model.zikir.reset() }
        }
    }

    /// Zikrin adı aynı zamanda seçim menüsüdür.
    private var chooser: some View {
        Menu {
            Picker(L("Zikir"), selection: $model.zikir.selectedID) {
                ForEach(model.zikir.all) { Text($0.target > 0 ? "\($0.name) (\($0.target))" : $0.name).tag($0.id) }
            }
            Button { showAdd = true } label: { Label(L("Yeni zikir ekle"), systemImage: "plus") }
        } label: {
            HStack(spacing: 8) {
                Text(zikir.name).font(.sky(30, .heavy, relativeTo: .title)).tracking(-0.5)
                    .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.leading)
                Image(systemName: "chevron.down").font(.body.weight(.bold))
                Spacer(minLength: 0)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
    }

    private var counter: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                BeadString(filled: count == 0 ? 0 : (count - 1) % 33 + 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: count)
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(count)")
                        .font(.custom("Schibsted Grotesk", fixedSize: 160).weight(.heavy))
                        .tracking(-4)
                        .lineLimit(1)
                        .minimumScaleFactor(0.3)
                    Text(zikir.target > 0 ? L("Tamamlanan tesbih: \(rounds)") : L("dokunarak sayın"))
                        .font(.sky(18, .semibold))
                }
                .frame(width: geo.size.width * 0.62, alignment: .leading)
                .padding(.leading, 22)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    private var bottom: some View {
        HStack {
            Text(L("Bugün çekilen: \(model.goals.count(.zikir, on: model.today))"))
            Spacer()
            Button {
                if model.zikir.undo() { model.goals.record(.zikir, -1, on: model.today) }
            } label: {
                Text(L("Geri al")).padding(.horizontal, 18).frame(minHeight: 48)
                    .overlay(Rectangle().stroke(.white, lineWidth: 2)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(count == 0 && rounds == 0)
        }
        .font(.sky(17, .bold))
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(Self.dark)
    }

    private func tap() {
        let completed = model.zikir.increment()
        model.goals.record(.zikir, 1, on: model.today)
        if completed {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}

/// Ekranın kenarında kıvrılan 33 taneli tesbih; çekilen taneler beyaz, sonuncusu büyüktür.
private struct BeadString: View {
    let filled: Int
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        GeometryReader { geo in
            let points = (0..<33).map { position($0, in: geo.size) }
            // Kısa ekranda taneler birbirine binmesin.
            let bead = min(18, (geo.size.height - 44) / 32 * 0.88)
            ZStack {
                Path { $0.addLines(points) }.stroke(Color.black.opacity(0.28), lineWidth: 3)
                ForEach(0..<33, id: \.self) { i in
                    let last = i == filled - 1
                    Circle()
                        .fill(i < filled ? Color.white : Color(red: 0.85, green: 0.54, blue: 0.65))
                        .frame(width: last ? bead * 2 : bead, height: last ? bead * 2 : bead)
                        .position(points[i])
                        .zIndex(last ? 1 : 0)
                }
            }
            // Yer elle aynalanıyor; SwiftUI taneleri ikinci kez çevirmesin.
            .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityHidden(true)
    }

    private func position(_ i: Int, in size: CGSize) -> CGPoint {
        let t = Double(i) / 32
        let sway = min(46, size.width * 0.11)
        let x = size.width - sway - 24 - sway * sin(t * .pi * 1.9)
        return CGPoint(x: direction == .rightToLeft ? size.width - x : x, y: 22 + t * (size.height - 44))
    }
}

/// Kullanıcının kendi zikri: adı ve kaçta bir tamamlanacağı.
private struct NewZikirSheet: View {
    let onSave: (String, Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var target = 33

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SkyField(L("Zikrin adı"), text: $name)
                    SectionLabel(L("Tesbih"))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach([33, 99, 100, 300, 500, 1000], id: \.self) { n in
                            SkyButton("\(n)", on: target == n) { target = n }
                        }
                    }
                    SkyButton(L("Serbest sayaç"), on: target == 0) { target = 0 }
                    IntroButton(L("Ekle"), .gunes) { onSave(name, target); dismiss() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(22)
            }
            .skySheet(L("Yeni zikir ekle"), color: Sky.dawn)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { dismiss() } }
            }
        }
        .presentationDetents([.height(500), .large])
    }
}

/// Tamamlanan tesbih sayısını ve sayacı elle ayarlar; yanlışlıkla sıfırlanan sayı geri girilebilir.
private struct ZikirCountSheet: View {
    let zikir: Zikir
    let onSave: (Int, Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var roundDigits: [Int]
    @State private var countDigits: [Int]
    @State private var count: Int

    init(zikir: Zikir, count: Int, rounds: Int, onSave: @escaping (Int, Int) -> Void) {
        self.zikir = zikir
        self.onSave = onSave
        _count = State(initialValue: count)
        _roundDigits = State(initialValue: DigitWheels.digits(rounds, maximum: ZikirState.maximumEntry))
        _countDigits = State(initialValue: DigitWheels.digits(count, maximum: ZikirState.maximumEntry))
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if zikir.target > 0 {
                    SectionLabel(L("Tamamlanan tesbih"))
                    DigitWheels(digits: $roundDigits).frame(height: 130)
                    SectionLabel(L("Sayaç"))
                    Picker(L("Sayaç"), selection: $count) {
                        ForEach(0..<zikir.target, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 130)
                    .clipped()
                } else {
                    SectionLabel(L("Sayaç"))
                    DigitWheels(digits: $countDigits).frame(height: 170)
                }
                IntroButton(L("Kaydet"), .gunes) {
                    onSave(zikir.target > 0 ? count : DigitWheels.value(countDigits), DigitWheels.value(roundDigits))
                    dismiss()
                }
            }
            .padding(22)
            .skySheet(zikir.name, color: Sky.dawn)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { dismiss() } }
            }
        }
        .presentationDetents(zikir.target > 0 ? [.height(540), .large] : [.height(380)])
    }
}
