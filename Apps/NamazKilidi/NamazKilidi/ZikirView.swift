import SwiftUI
import UIKit
import KilitCore
import KilitDesign

/// Zikirmatik: büyük dokunma alanı, hedef halkası, tamamlanan tesbih sayısı, titreşim.
struct ZikirView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @State private var pulse = false
    @State private var confirmReset = false
    @State private var showEdit = false

    var body: some View {
        let z = model.zikir.selected
        let count = model.zikir.count(z.id)
        let rounds = model.zikir.rounds[z.id] ?? 0
        NavigationStack {
            VStack(spacing: Spacing.l) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.s) {
                        ForEach(Zikir.presets) { preset in
                            let selected = preset.id == z.id
                            Button {
                                model.zikir.selectedID = preset.id
                            } label: {
                                Text(preset.name)
                                    .font(.subheadline.weight(selected ? .semibold : .regular))
                                    .padding(.horizontal, Spacing.m)
                                    .padding(.vertical, Spacing.s)
                                    .background(selected ? theme.accent : theme.card, in: Capsule())
                                    .foregroundStyle(selected ? theme.card : .primary)
                                    .overlay(Capsule().stroke(theme.track, lineWidth: selected ? 0 : 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, Spacing.m)
                }

                Spacer(minLength: 0)

                Button(action: tap) {
                    ZStack {
                        Circle().fill(theme.card)
                        Circle().stroke(theme.track, lineWidth: 14).padding(14)
                        if z.target > 0 {
                            Circle()
                                .trim(from: 0, to: Double(count) / Double(z.target))
                                .stroke(theme.accent, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .padding(14)
                                .animation(.easeOut(duration: 0.15), value: count)
                        }
                        VStack(spacing: 4) {
                            Text("\(count)")
                                .font(.system(size: 72, weight: .light, design: .rounded))
                                .monospacedDigit()
                            Text(z.target > 0 ? "/ \(z.target)" : L("dokunarak sayın"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 280, height: 280)
                    .scaleEffect(pulse ? 0.97 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(z.name), \(count)")
                .accessibilityHint(L("Saymak için dokunun"))

                Button { showEdit = true } label: {
                    Label(z.target > 0 ? L("Tamamlanan tesbih: \(rounds)") : L("Sayıyı düzenle"), systemImage: "pencil")
                        .font(.subheadline)
                        .monospacedDigit()
                        .padding(.horizontal, Spacing.m)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityHint(L("Sayıyı kaydırarak değiştirmek için dokunun"))

                Spacer(minLength: 0)
            }
            .padding(.vertical, Spacing.m)
            .frame(maxWidth: .infinity)
            .background(theme.background.ignoresSafeArea())
            .navigationTitle(L("Zikir"))
            .toolbar {
                Button {
                    confirmReset = true
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .accessibilityLabel(L("Sıfırla"))
            }
            .sheet(isPresented: $showEdit) {
                ZikirCountSheet(zikir: z, count: count, rounds: rounds) { model.zikir.set(count: $0, rounds: $1) }
            }
            .confirmationDialog(L("\(z.name) sayacı sıfırlansın mı?"), isPresented: $confirmReset, titleVisibility: .visible) {
                Button(L("Sıfırla"), role: .destructive) { model.zikir.reset() }
            }
        }
    }

    private func tap() {
        let completed = model.zikir.increment()
        if completed {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        withAnimation(.easeOut(duration: 0.08)) { pulse = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.easeOut(duration: 0.12)) { pulse = false }
        }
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
            VStack(spacing: Spacing.m) {
                if zikir.target > 0 {
                    Text(L("Tamamlanan tesbih")).font(.headline)
                    DigitWheels(digits: $roundDigits).frame(height: 130)
                    Text(L("Sayaç")).font(.headline)
                    Picker(L("Sayaç"), selection: $count) {
                        ForEach(0..<zikir.target, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 130)
                    .clipped()
                } else {
                    Text(L("Sayaç")).font(.headline)
                    DigitWheels(digits: $countDigits).frame(height: 170)
                }
                PrimaryButton(L("Kaydet")) {
                    onSave(zikir.target > 0 ? count : DigitWheels.value(countDigits), DigitWheels.value(roundDigits))
                    dismiss()
                }
            }
            .padding(Spacing.l)
            .navigationTitle(zikir.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { dismiss() } }
            }
        }
        .presentationDetents(zikir.target > 0 ? [.height(540), .large] : [.height(380)])
    }
}
