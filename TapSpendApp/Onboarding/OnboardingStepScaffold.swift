import ExpenseCore
import SwiftUI

/// The layout every onboarding step shares: progress label, symbol, title, message, the step's own
/// content and the action buttons pinned to the bottom. Keeping it in one place keeps the steps
/// consistent and lets each step view describe only what is different.
struct OnboardingStepScaffold<Content: View>: View {
    let step: OnboardingStep
    let symbol: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var primaryTitle: LocalizedStringKey
    var isPrimaryEnabled: Bool
    /// True when `content` is the sections of a `List`, which then scrolls the header with it.
    var contentIsList: Bool
    let onPrimary: () -> Void
    @ViewBuilder let content: Content

    init(
        step: OnboardingStep,
        symbol: String,
        title: LocalizedStringKey,
        message: LocalizedStringKey,
        primaryTitle: LocalizedStringKey = "onboarding.continue",
        isPrimaryEnabled: Bool = true,
        contentIsList: Bool = false,
        onPrimary: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.step = step
        self.symbol = symbol
        self.title = title
        self.message = message
        self.primaryTitle = primaryTitle
        self.isPrimaryEnabled = isPrimaryEnabled
        self.contentIsList = contentIsList
        self.onPrimary = onPrimary
        self.content = content()
    }

    var body: some View {
        scrollingContent
        .safeAreaInset(edge: .bottom) {
            Button(primaryTitle, action: onPrimary)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .disabled(!isPrimaryEnabled)
                .padding()
                // Opaque, so text scrolling under the button at large text sizes cannot overlap it.
                .background(.bar)
                .accessibilityIdentifier("onboarding.primary")
        }
        // `.contain` makes this a real container element. Without it the identifier is pushed down
        // onto every child, replacing their own (the primary button then reads as "onboarding.<step>").
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.\(step)")
    }

    @ViewBuilder
    private var scrollingContent: some View {
        if contentIsList {
            List {
                header
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                content
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    content
                }
                .padding(.horizontal)
                .padding(.top, 32)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Text(progressLabel)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Image(systemName: symbol)
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(title)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var progressLabel: String {
        String(format: String(localized: "onboarding.step.format"), step.number, OnboardingStep.count)
    }
}

extension OnboardingStepScaffold where Content == EmptyView {
    init(
        step: OnboardingStep,
        symbol: String,
        title: LocalizedStringKey,
        message: LocalizedStringKey,
        primaryTitle: LocalizedStringKey = "onboarding.continue",
        isPrimaryEnabled: Bool = true,
        onPrimary: @escaping () -> Void
    ) {
        self.init(
            step: step, symbol: symbol, title: title, message: message,
            primaryTitle: primaryTitle, isPrimaryEnabled: isPrimaryEnabled,
            onPrimary: onPrimary, content: { EmptyView() }
        )
    }
}

/// One short statement with a symbol, read by VoiceOver as a single item.
struct OnboardingFactRow: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @ScaledMetric(relativeTo: .title2) private var iconWidth: CGFloat = 32

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
