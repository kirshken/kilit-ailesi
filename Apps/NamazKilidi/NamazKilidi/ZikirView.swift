import SwiftUI
import UIKit
import KilitCore
import KilitDesign

/// Zikirmatik: büyük dokunma alanı, hedef halkası, tur sayısı, titreşim.
struct ZikirView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @State private var pulse = false
    @State private var confirmReset = false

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

                Text(rounds == 0 ? L("Henüz tur yok") : L("\(rounds) tur tamamlandı"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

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
