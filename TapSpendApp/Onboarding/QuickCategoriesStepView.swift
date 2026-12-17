import ExpenseCore
import SwiftUI

/// Step 2: choose the categories offered first when a payment needs one (requirements 1.3, 3.1).
struct QuickCategoriesStepView: View {
    let model: QuickCategoriesModel
    let onContinue: () -> Void

    var body: some View {
        OnboardingStepScaffold(
            step: .quickCategories,
            symbol: "square.grid.2x2",
            title: "onboarding.quick.title",
            message: "onboarding.quick.message",
            isPrimaryEnabled: model.canContinue,
            onPrimary: save
        ) {
            VStack(spacing: 12) {
                switch model.phase {
                case .loading:
                    ProgressView()
                case .loadFailed:
                    loadFailure
                case .ready, .saving, .saveFailed:
                    choices
                }
            }
        }
        .task { await model.load() }
    }

    private var choices: some View {
        VStack(spacing: 8) {
            Text(countLabel)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("onboarding.quick.count")
            ForEach(model.categories) { category in
                CategoryChoiceRow(
                    category: category,
                    isSelected: model.selection.contains(category.id),
                    isEnabled: model.isEditable && (model.selection.contains(category.id) || !model.selection.isFull)
                ) {
                    model.toggle(category.id)
                }
            }
            if model.phase == .saveFailed {
                Text("onboarding.quick.saveFailed")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private var loadFailure: some View {
        VStack(spacing: 12) {
            Text("onboarding.quick.loadFailed")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("onboarding.retry") { Task { await model.load() } }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("onboarding.quick.retry")
        }
    }

    private var countLabel: String {
        String(
            format: String(localized: "onboarding.quick.count.format"),
            model.selection.ids.count, QuickSetPolicy.maximumCount
        )
    }

    private func save() {
        Task { if await model.save() { onContinue() } }
    }
}

/// One selectable category, announced by VoiceOver as a button that is selected or not.
private struct CategoryChoiceRow: View {
    let category: CategorySnapshot
    let isSelected: Bool
    let isEnabled: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack {
                Label(category.name, systemImage: category.symbolName)
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .accessibilityHidden(true)
            }
            .padding()
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("onboarding.category.\(category.builtInKey ?? category.id.uuidString)")
    }
}
