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
                .foregroundStyle(.white)
                .background(theme.accent, in: RoundedRectangle(cornerRadius: Spacing.radius))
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

/// Yumuşak arka planlı kart.
public struct Card<Content: View>: View {
    @Environment(\.kilitTheme) private var theme
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) { content }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.accentSoft, in: RoundedRectangle(cornerRadius: Spacing.radius))
    }
}

/// Karşılama ekranlarının ortak düzeni: başlık, açıklama, tek ana düğme.
public struct OnboardingPage: View {
    private let systemImage: String
    private let title: String
    private let message: String
    private let buttonTitle: String
    private let action: () -> Void
    @Environment(\.kilitTheme) private var theme

    public init(systemImage: String, title: String, message: String, buttonTitle: String, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.buttonTitle = buttonTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            Image(systemName: systemImage)
                .font(.system(size: 56))
                .foregroundStyle(theme.accent)
            Text(title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            PrimaryButton(buttonTitle, action: action)
        }
        .padding(Spacing.l)
    }
}
#endif
