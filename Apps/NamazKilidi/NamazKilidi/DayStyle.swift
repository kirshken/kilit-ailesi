import SwiftUI
import KilitCore
import KilitDesign

/// Günün gökyüzü renkleri: her vaktin kendi rengi vardır, açık ve koyu temada aynıdır.
enum Sky {
    static let ink = Color(red: 0.078, green: 0.082, blue: 0.169)
    static let night = Color(red: 0.114, green: 0.137, blue: 0.314)
    static let amber = Color(red: 0.949, green: 0.663, blue: 0.231)
    static let day = Color(red: 0.165, green: 0.435, blue: 0.678)
    static let sunset = Color(red: 0.765, green: 0.235, blue: 0.145)

    /// Düz zemin: kart yoktur, içerik doğrudan bunun üstündedir.
    static let paper = KilitTheme.dynamic(light: (1, 1, 1), dark: (0.063, 0.067, 0.114))
    /// Gece renginin zemin üstünde küçük işaret olarak kullanılan hâli; koyu temada açılır.
    static let nightMark = KilitTheme.dynamic(light: (0.114, 0.137, 0.314), dark: (0.55, 0.59, 0.9))
    static let line = KilitTheme.dynamic(light: (0.863, 0.863, 0.902), dark: (0.2, 0.21, 0.29))
}

extension TimeSlot {
    var color: Color {
        switch self {
        case .imsak: return Sky.night
        case .gunes: return Color(red: 0.69, green: 0.267, blue: 0.416)
        case .ogle: return Sky.day
        case .ikindi: return Sky.amber
        case .aksam: return Sky.sunset
        case .yatsi: return Color(red: 0.169, green: 0.106, blue: 0.271)
        }
    }

    /// Şeridin üstündeki yazı rengi.
    var onColor: Color { self == .ikindi ? Sky.ink : .white }
}

extension Font {
    /// Uygulamanın yazı tipi. İçinde olmayan harfler (Arapça, Çince) sistem yazı tipiyle gösterilir.
    static func sky(_ size: CGFloat, _ weight: Font.Weight = .medium, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Schibsted Grotesk", size: size, relativeTo: style).weight(weight)
    }

    static func mushaf(_ size: CGFloat) -> Font { .custom("Amiri Quran", size: size) }
}

/// Ekranın altına oturan düz sekme çubuğu; seçili sekmenin üstünde kendi renginde bir çizgi vardır.
struct SkyTabBar<Tab: Hashable>: View {
    struct Item: Identifiable {
        let tab: Tab
        let title: String
        let color: Color
        var id: Tab { tab }
    }

    @Binding var selection: Tab
    let items: [Item]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let selected = item.tab == selection
                Button { selection = item.tab } label: {
                    VStack(spacing: 0) {
                        Rectangle().fill(selected ? item.color : Sky.line).frame(height: selected ? 5 : 1).frame(height: 5, alignment: .top)
                        Text(item.title)
                            .font(.sky(15, selected ? .heavy : .medium))
                            .foregroundStyle(selected ? Color.primary : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 3)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background(Sky.paper.ignoresSafeArea(edges: .bottom))
        .accessibilityElement(children: .contain)
    }
}

/// Kartsız bölüm satırı: başlık, açıklama, ince ayraç.
struct SkyRow<Content: View>: View {
    let title: String
    var showsArrow = true
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.sky(22, .bold, relativeTo: .title2)).foregroundStyle(.primary)
                content
                    .font(.sky(16, relativeTo: .callout))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if showsArrow {
                Image(systemName: "arrow.forward").font(.body.weight(.bold)).foregroundStyle(.primary)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
    }
}
