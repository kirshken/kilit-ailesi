import SwiftUI
import KilitDesign

/// Takip sekmesi: kilit ve seri ile kaza aynı yerde. Kilitsiz sürümde yalnızca kaza.
struct TrackingView: View {
    @Environment(\.kilitTheme) private var theme
    @State private var section = Part.kilit

    enum Part: String, CaseIterable { case kilit = "Kilit ve seri", kaza = "Kaza" }

    var body: some View {
        if AppConfig.lockFeatureEnabled {
            VStack(spacing: 0) {
                Picker("Bölüm", selection: $section) {
                    ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                switch section {
                case .kilit: NavigationStack { LockTabView() }
                case .kaza: KazaView()
                }
            }
            .background(theme.background.ignoresSafeArea())
        } else {
            KazaView()
        }
    }
}
