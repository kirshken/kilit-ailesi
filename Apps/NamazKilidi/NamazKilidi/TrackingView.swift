import KilitCore
import SwiftUI
import KilitDesign

/// Takip sekmesi: kilit ve seri ile kaza aynı yerde. Kilitsiz sürümde yalnızca kaza.
struct TrackingView: View {
    @Environment(\.kilitTheme) private var theme
    @State private var section = Part.kilit

    enum Part: String, CaseIterable {
        case kilit, kaza

        var title: String { self == .kilit ? L("Kilit ve seri") : L("Kaza") }
    }

    /// iPad'de sekme çubuğu üsttedir ve bu ekranın üstüne biner; seçici onun altından başlar.
    private var topInset: CGFloat {
        if #available(iOS 18.0, *), UIDevice.current.userInterfaceIdiom == .pad { return 56 }
        return Spacing.s
    }

    var body: some View {
        if AppConfig.lockFeatureEnabled {
            VStack(spacing: 0) {
                Picker(L("Bölüm"), selection: $section) {
                    ForEach(Part.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Spacing.m)
                .padding(.top, topInset)
                .padding(.bottom, Spacing.s)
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
