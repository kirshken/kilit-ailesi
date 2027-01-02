import SwiftUI
import UIKit
import KilitCore
import KilitDesign

/// Kaza takibi: her vakit için borç sayısı; kıldıkça düşer.
struct KazaView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showAddDays = false
    @State private var days = 30
    @State private var editing: KazaLog.Kind?
    @State private var confirmReset = false
    /// Son sıfırlamadan önceki kayıt; "Geri al" için. Sayılar yeniden değişince silinir.
    @State private var beforeReset: KazaLog?

    private static let color = Sky.sunset

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SkyBanner(color: Self.color) {
                    Text("\(model.kaza.total)")
                        .font(.custom("Schibsted Grotesk", fixedSize: 96).weight(.heavy))
                        .tracking(-3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(L("Toplam kaza")).font(.sky(22, .heavy, relativeTo: .title2))
                    Text(L("Kıldığınız her kazada eksiye dokunun. Sayıyı hızlıca değiştirmek için üstüne dokunup kaydırın. Bilgiler yalnızca telefonunuzda."))
                        .font(.sky(16, relativeTo: .callout))
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(KazaLog.Kind.allCases, id: \.self) { row($0) }
                VStack(spacing: Spacing.s) {
                    if let saved = beforeReset {
                        SkyButton(L("Sıfırlamayı geri al (\(saved.total.formatted()) kaza)"), on: true) {
                            model.kaza = saved
                            beforeReset = nil
                        }
                    }
                    SkyButton(L("Gün sayısıyla ekle")) { showAddDays = true }
                    if model.kaza.total > 0 {
                        Button(role: .destructive) { confirmReset = true } label: {
                            Text(L("Tümünü sıfırla")).font(.sky(17, .bold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .contentShape(Rectangle())
                        }
                        .confirmationDialog(L("Bütün kaza sayıları sıfırlansın mı?"), isPresented: $confirmReset, titleVisibility: .visible) {
                            Button(L("Tümünü sıfırla"), role: .destructive) {
                                beforeReset = model.kaza
                                model.kaza.reset()
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            }
                            Button(L("Vazgeç"), role: .cancel) {}
                        } message: {
                            Text(L("Toplam \(model.kaza.total) kaza silinir. Bu ekrandan ayrılmadan geri alabilirsiniz."))
                        }
                    }
                }
                .padding(22)
            }
        }
        .skyPage(L("Kaza"), color: Self.color)
        .sheet(isPresented: $showAddDays) { addDaysSheet }
        .sheet(item: $editing) { kind in
            KazaCountSheet(kind: kind, value: model.kaza[kind]) { model.kaza.set(kind, to: $0) }
        }
        .onChange(of: model.kaza) { if $0.total > 0 { beforeReset = nil } }
        .onDisappear { beforeReset = nil }
    }

    private func row(_ kind: KazaLog.Kind) -> some View {
        HStack(spacing: 4) {
            Text(kind.title).font(.sky(21, .bold, relativeTo: .title3))
            Spacer()
            Button {
                model.kaza.pray(kind)
                if kind != .oruc { model.goals.record(.kaza, 1, on: model.today) }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: "minus").font(.body.weight(.bold)).frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.kaza[kind] == 0)
            .accessibilityLabel(L("\(kind.title) kazası kıldım"))
            Button {
                editing = kind
            } label: {
                Text("\(model.kaza[kind])")
                    .font(.sky(22, .heavy, relativeTo: .title2))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
                    .frame(width: 84, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("\(kind.title): \(model.kaza[kind]) kaza"))
            .accessibilityHint(L("Sayıyı kaydırarak değiştirmek için dokunun"))
            Button {
                model.kaza.add(kind)
            } label: {
                Image(systemName: "plus").font(.body.weight(.bold)).frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("\(kind.title) kazası ekle"))
        }
        .padding(.vertical, 8)
        .padding(.leading, 22)
        .padding(.trailing, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
    }

    private var addDaysSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text(L("Kaç günlük namaz eklensin? Her güne 5 vakit ve vitir eklenir."))
                    .font(.sky(18, .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Picker(L("Gün"), selection: $days) {
                    ForEach([1, 7, 15, 30, 60, 90, 180, 365, 730, 1095, 1825, 3650], id: \.self) { d in
                        Text(d >= 365 && d % 365 == 0 ? L("\(d / 365) yıl") : L("\(d) gün")).tag(d)
                    }
                }
                .pickerStyle(.wheel)
                IntroButton(L("Ekle"), .aksam) {
                    model.kaza.addDays(days)
                    showAddDays = false
                }
            }
            .padding(22)
            .skySheet(L("Gün ekle"), color: Self.color)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { showAddDays = false } }
            }
        }
        .presentationDetents([.medium])
    }
}

extension KazaLog.Kind: Identifiable {
    public var id: String { rawValue }
}

/// Kaza sayısını basamak basamak kaydırarak ayarlar: binlerce kaza birkaç saniyede girilir.
struct KazaCountSheet: View {
    let kind: KazaLog.Kind
    let onSave: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var digits: [Int]

    init(kind: KazaLog.Kind, value: Int, onSave: @escaping (Int) -> Void) {
        self.kind = kind
        self.onSave = onSave
        _digits = State(initialValue: DigitWheels.digits(value, maximum: KazaLog.maximumEntry))
    }

    private var value: Int { DigitWheels.value(digits) }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text(L("\(value) kaza"))
                    .font(.sky(40, .heavy, relativeTo: .largeTitle))
                    .tracking(-1)
                DigitWheels(digits: $digits)
                .frame(height: 170)
                VStack(spacing: Spacing.s) {
                    SkyButton(L("Sıfırla")) { withAnimation { digits = digits.map { _ in 0 } } }
                    IntroButton(L("Kaydet"), .aksam) {
                        onSave(value)
                        dismiss()
                    }
                }
            }
            .padding(22)
            .skySheet(L("\(kind.title) kazası"), color: Sky.sunset)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { dismiss() } }
            }
        }
        .presentationDetents([.height(460), .large])
    }
}

/// Her basamağı ayrı kaydırılan sayı girişi (kaza ve zikir).
struct DigitWheels: View {
    @Binding var digits: [Int]

    static func digits(_ value: Int, maximum: Int) -> [Int] {
        var rest = min(max(0, value), maximum)
        var result: [Int] = []
        for _ in 0..<String(maximum).count { result.insert(rest % 10, at: 0); rest /= 10 }
        return result
    }

    static func value(_ digits: [Int]) -> Int { digits.reduce(0) { $0 * 10 + $1 } }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(digits.indices, id: \.self) { i in
                Picker(L("Basamak"), selection: $digits[i]) {
                    ForEach(0..<10, id: \.self) { Text("\($0)").font(.title2).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .clipped()
                .accessibilityLabel(L("\(Int(pow(10, Double(digits.count - 1 - i)))) basamağı"))
            }
        }
    }
}
