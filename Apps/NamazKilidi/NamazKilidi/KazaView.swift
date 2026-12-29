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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.m) {
                    Card {
                        SectionLabel("Toplam kaza")
                        Text("\(model.kaza.total)")
                            .font(.system(size: 48, weight: .light, design: .rounded))
                            .monospacedDigit()
                        Text("Kıldığınız her kazada eksiye dokunun. Bilgiler yalnızca telefonunuzda.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 0) {
                        ForEach(KazaLog.Kind.allCases, id: \.self) { kind in
                            row(kind)
                            if kind != .vitir { Divider().padding(.leading, Spacing.m) }
                        }
                    }
                    .padding(.vertical, Spacing.xs)
                    .background(theme.card, in: RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous).stroke(theme.track.opacity(0.6), lineWidth: 0.5))

                    SecondaryButton("Gün sayısıyla ekle") { showAddDays = true }
                }
                .padding(Spacing.m)
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("Kaza")
            .sheet(isPresented: $showAddDays) { addDaysSheet }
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
            .accessibilityLabel("\(kind.title) kazası kıldım")
            Text("\(model.kaza[kind])")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .frame(minWidth: 52)
            Button {
                model.kaza.add(kind)
            } label: {
                Image(systemName: "plus").frame(width: 36, height: 36)
                    .background(theme.track.opacity(0.5), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(kind.title) kazası ekle")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s + 2)
    }

    private var addDaysSheet: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                Text("Kaç günlük namaz eklensin? Her güne 5 vakit ve vitir eklenir.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Picker("Gün", selection: $days) {
                    ForEach([1, 7, 15, 30, 60, 90, 180, 365, 730, 1095, 1825, 3650], id: \.self) { d in
                        Text(d >= 365 && d % 365 == 0 ? "\(d / 365) yıl" : "\(d) gün").tag(d)
                    }
                }
                .pickerStyle(.wheel)
                PrimaryButton("Ekle") {
                    model.kaza.addDays(days)
                    showAddDays = false
                }
            }
            .padding(Spacing.l)
            .navigationTitle("Gün ekle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { showAddDays = false } }
            }
        }
        .presentationDetents([.medium])
    }
}
