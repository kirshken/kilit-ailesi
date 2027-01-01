#if canImport(SwiftUI)
import SwiftUI

/// Ekrandaki tek ana düğme. Kural: her ekranda en fazla bir tane.
public struct PrimaryButton: View {
    @Environment(\.kilitTheme) private var theme
    private let title: String
    private let action: () -> Void

    public init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(theme.card)
                .background(theme.accent, in: Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// İkincil, sade metin düğmesi.
public struct SecondaryButton: View {
    @Environment(\.kilitTheme) private var theme
    private let title: String
    private let action: () -> Void

    public init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(title, action: action)
            .font(.body)
            .foregroundStyle(theme.accent)
            .frame(maxWidth: .infinity, minHeight: 44)
    }
}

/// Kartsız bölüm: içerik doğrudan zeminde durur, altında ince bir çizgi vardır.
public struct Card<Content: View>: View {
    @Environment(\.kilitTheme) private var theme
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) { content }
            .padding(.vertical, Spacing.m)
            .padding(.horizontal, Spacing.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.track).frame(height: 1) }
    }
}

/// Simgeli bilgi satırı: küçük renkli simge, kalın başlık, kısa açıklama.
public struct InfoRow: View {
    @Environment(\.kilitTheme) private var theme
    private let systemImage: String
    private let title: String
    private let message: String

    public init(systemImage: String, title: String, message: String) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
    }

    public var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 40, height: 40)
                .background(theme.accentSoft, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: Spacing.lines(2)) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(message).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}
#endif
