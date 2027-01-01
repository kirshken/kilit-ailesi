import SwiftUI
import UIKit
import ObjectiveC
import KilitCore
import KilitDesign

extension TimeSlot {
    private var slot: NotifySlot {
        switch self {
        case .imsak: return .imsak
        case .gunes: return .gunes
        case .ogle: return .ogle
        case .ikindi: return .ikindi
        case .aksam: return .aksam
        case .yatsi: return .yatsi
        }
    }

    var color: Color { slot.color }
    /// Şeridin üstündeki yazı rengi.
    var onColor: Color { slot.onColor }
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
            VStack(alignment: .leading, spacing: Spacing.lines(4)) {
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

/// Kartsız bölüm: içerik zeminde, altında açıklaması ve ince çizgi.
struct SkySection<Content: View>: View {
    var title: String?
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { SectionLabel(title).accessibilityAddTraits(.isHeader) }
            content
            if let note {
                Text(note)
                    .font(.sky(14, relativeTo: .footnote))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.sky(17))
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
    }
}

/// Köşeli düz düğme; `on` seçili olanı sarı gösterir.
struct SkyButton: View {
    let title: String
    var on = false
    let action: () -> Void

    init(_ title: String, on: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.on = on
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.sky(16, .bold, relativeTo: .callout))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(on ? Sky.ink : Color.primary)
                .background(on ? Sky.amber : Color.secondary.opacity(0.14))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Sayfanın başındaki tam genişlik renkli bölüm.
struct SkyBanner<Content: View>: View {
    let color: Color
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lines(4)) { content }
            .font(.sky(17, .semibold))
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(color == Sky.amber ? Sky.ink : .white)
            // Aşağı çekince üstte zemin rengi görünmesin.
            .background(alignment: .bottom) { color.padding(.top, -800) }
    }
}

extension View {
    /// Renkli başlıklı sayfa: gezinme çubuğu başlıkla aynı renkte, zemin düz.
    func skyPage(_ title: String, color: Color) -> some View {
        let light = color == Sky.amber
        return background(Sky.paper.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(color, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(light ? .light : .dark, for: .navigationBar)
            .statusBarText(light ? .dark : .light)
    }
}

extension View {
    /// Alttan açılan pencere: renkli başlık çubuğu, düz zemin. Durum çubuğuna dokunmaz.
    func skySheet(_ title: String, color: Color) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Sky.paper.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(color, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(color == Sky.amber ? .light : .dark, for: .navigationBar)
    }
}

extension View {
    /// Ekranın üstü renkliyken saat ve pil yazısının rengi. SwiftUI bunu gezinme çubuğundan
    /// almıyor; sistemin kendi seçimi de sayfa geçişlerinde yanılabiliyor.
    func statusBarText(_ color: ColorScheme) -> some View { modifier(StatusBarText(style: color == .dark ? .darkContent : .lightContent)) }
}

private struct StatusBarText: ViewModifier {
    let style: UIStatusBarStyle
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { StatusBar.set(style, for: id) }
            .onChange(of: style) { StatusBar.set($0, for: id) }
            .onDisappear { StatusBar.clear(id) }
    }
}

/// Görünen ekranın istediği durum çubuğu rengi; istek yoksa sistemin seçimi geçerlidir.
@MainActor private enum StatusBar {
    private static var requests: [(id: UUID, style: UIStatusBarStyle)] = []

    static func set(_ style: UIStatusBarStyle, for id: UUID) {
        requests.removeAll { $0.id == id }
        requests.append((id, style))
        update()
    }

    static func clear(_ id: UUID) {
        requests.removeAll { $0.id == id }
        update()
    }

    private static func update() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                guard let root = window.rootViewController else { continue }
                install(on: root)
                root.setNeedsStatusBarAppearanceUpdate()
            }
        }
    }

    /// Kök denetleyici SwiftUI'nindir; rengi sorulduğunda bizim cevabımızı versin.
    private static func install(on root: UIViewController) {
        guard let base = object_getClass(root) else { return }
        let suffix = "_DurumCubugu"
        let name = NSStringFromClass(base)
        guard !name.hasSuffix(suffix) else { return }
        if let ready = NSClassFromString(name + suffix) { object_setClass(root, ready); return }
        guard let made = objc_allocateClassPair(base, name + suffix, 0) else { return }
        let style: @convention(block) (AnyObject) -> Int = { _ in
            MainActor.assumeIsolated { (requests.last?.style ?? .default).rawValue }
        }
        let child: @convention(block) (AnyObject) -> UIViewController? = { _ in nil }
        for (selector, block) in [(#selector(getter: UIViewController.preferredStatusBarStyle), style as Any),
                                  (#selector(getter: UIViewController.childForStatusBarStyle), child as Any)] {
            guard let method = class_getInstanceMethod(UIViewController.self, selector) else { continue }
            class_addMethod(made, selector, imp_implementationWithBlock(block), method_getTypeEncoding(method))
        }
        objc_registerClassPair(made)
        object_setClass(root, made)
    }
}
