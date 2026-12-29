import SwiftUI
import UIKit
import KilitCore
import KilitDesign

/// Kaza takibi: her vakit için borç sayısı; kıldıkça düşer.
struct KazaView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @State private var showAddDays = false
    @State private var days = 30
    @State private var editing: KazaLog.Kind?
    @State private var confirmReset = false
    /// Son sıfırlamadan önceki kayıt; "Geri al" için. Sayılar yeniden değişince silinir.
    @State private var beforeReset: KazaLog?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.m) {
                    Card {
                        SectionLabel(L("Toplam kaza"))
                        Text("\(model.kaza.total)")
                            .font(.system(size: 48, weight: .light, design: .rounded))
                            .monospacedDigit()
                        Text(L("Kıldığınız her kazada eksiye dokunun. Sayıyı hızlıca değiştirmek için üstüne dokunup kaydırın. Bilgiler yalnızca telefonunuzda."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 0) {
                        ForEach(KazaLog.Kind.allCases, id: \.self) { kind in
                            row(kind)
                            if kind != KazaLog.Kind.allCases.last { Divider().padding(.leading, Spacing.m) }
                        }
                    }
                    .padding(.vertical, Spacing.xs)
                    .background(theme.card, in: RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous).stroke(theme.track.opacity(0.6), lineWidth: 0.5))

                    if let saved = beforeReset {
                        SecondaryButton(L("Sıfırlamayı geri al (\(saved.total.formatted()) kaza)")) {
                            model.kaza = saved
                            beforeReset = nil
                        }
                    }
                    SecondaryButton(L("Gün sayısıyla ekle")) { showAddDays = true }
                    if model.kaza.total > 0 {
                        Button(L("Tümünü sıfırla"), role: .destructive) { confirmReset = true }
                            .frame(maxWidth: .infinity, minHeight: 44)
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
                .padding(Spacing.m)
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle(L("Kaza"))
            .sheet(isPresented: $showAddDays) { addDaysSheet }
            .sheet(item: $editing) { kind in
                KazaCountSheet(kind: kind, value: model.kaza[kind]) { model.kaza.set(kind, to: $0) }
            }
            .onChange(of: model.kaza) { if $0.total > 0 { beforeReset = nil } }
            .onDisappear { beforeReset = nil }
        }
    }

    private func row(_ kind: KazaLog.Kind) -> some View {
        HStack(spacing: Spacing.m) {
            Text(kind.title).font(.body.weight(.medium))
            Spacer()
            Button {
                model.kaza.pray(kind)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: "minus").frame(width: 36, height: 36)
                    .background(theme.accentSoft, in: Circle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.accent)
            .disabled(model.kaza[kind] == 0)
            .accessibilityLabel(L("\(kind.title) kazası kıldım"))
            Button {
                editing = kind
            } label: {
                Text("\(model.kaza[kind])")
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
                    .frame(width: 84, height: 36)
                    .background(theme.track.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("\(kind.title): \(model.kaza[kind]) kaza"))
            .accessibilityHint(L("Sayıyı kaydırarak değiştirmek için dokunun"))
            Button {
                model.kaza.add(kind)
            } label: {
                Image(systemName: "plus").frame(width: 36, height: 36)
                    .background(theme.track.opacity(0.5), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("\(kind.title) kazası ekle"))
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s + 2)
    }

    private var addDaysSheet: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                Text(L("Kaç günlük namaz eklensin? Her güne 5 vakit ve vitir eklenir."))
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Picker(L("Gün"), selection: $days) {
                    ForEach([1, 7, 15, 30, 60, 90, 180, 365, 730, 1095, 1825, 3650], id: \.self) { d in
                        Text(d >= 365 && d % 365 == 0 ? L("\(d / 365) yıl") : L("\(d) gün")).tag(d)
                    }
                }
                .pickerStyle(.wheel)
                PrimaryButton(L("Ekle")) {
                    model.kaza.addDays(days)
                    showAddDays = false
                }
            }
            .padding(Spacing.l)
            .navigationTitle(L("Gün ekle"))
            .navigationBarTitleDisplayMode(.inline)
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
            VStack(spacing: Spacing.m) {
                Text(L("\(value) kaza"))
                    .font(.system(size: 34, weight: .light, design: .rounded))
                    .monospacedDigit()
                DigitWheels(digits: $digits)
                .frame(height: 170)
                HStack {
                    SecondaryButton(L("Sıfırla")) { withAnimation { digits = digits.map { _ in 0 } } }
                    PrimaryButton(L("Kaydet")) {
                        onSave(value)
                        dismiss()
                    }
                }
            }
            .padding(Spacing.l)
            .navigationTitle(L("\(kind.title) kazası"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { dismiss() } }
            }
        }
        .presentationDetents([.medium])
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
