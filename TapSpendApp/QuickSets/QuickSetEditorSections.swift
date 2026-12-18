import ExpenseCore
import SwiftUI

/// The editor for one quick set, as the sections of a `List`: the chosen categories (reorderable),
/// the categories that can still be added, and the card-only actions. Onboarding and Settings both
/// embed it, so choosing quick categories looks and behaves the same everywhere.
///
/// Dragging needs edit mode, which the hosting screen turns on (Settings shows an Edit button).
struct QuickSetEditorSections: View {
    let model: QuickSetEditorModel

    var body: some View {
        switch model.phase {
        case .loading:
            Section {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("quickSet.loading")
            }
        case .loadFailed:
            loadFailure
        case .ready:
            selectedSection
            if model.isEditable { availableSection }
            if model.isFallingBack { customizeSection }
            if model.canReset { resetSection }
        }
    }

    private var selectedSection: some View {
        Section {
            ForEach(model.selected) { category in
                row(for: category, isSelected: true)
            }
            .onMove { source, destination in
                Task { await model.move(from: source, to: destination) }
            }
            .moveDisabled(!model.isEditable)
        } header: {
            Text(String(
                format: String(localized: "quickSet.count.format"),
                model.selected.count, model.maximumCount
            ))
            .accessibilityIdentifier("quickSet.count")
        } footer: {
            footer
        }
    }

    @ViewBuilder
    private var footer: some View {
        if let issue = model.issue {
            Text(issue.message)
                .foregroundStyle(.red)
                .accessibilityIdentifier("quickSet.issue")
        } else if model.isFallingBack {
            Text("quickSet.fallback.footer")
        }
    }

    private var availableSection: some View {
        Section("quickSet.section.available") {
            ForEach(model.available) { category in
                row(for: category, isSelected: false)
            }
        }
    }

    private var customizeSection: some View {
        Section {
            Button("quickSet.customize") { Task { await model.createOverride() } }
                .accessibilityIdentifier("quickSet.customize")
        }
    }

    private var resetSection: some View {
        Section {
            Button("quickSet.reset", role: .destructive) { Task { await model.reset() } }
                .accessibilityIdentifier("quickSet.reset")
        } footer: {
            Text("quickSet.reset.footer")
        }
    }

    private var loadFailure: some View {
        Section {
            Text("quickSet.loadFailed")
                .foregroundStyle(.secondary)
            Button("quickSet.retry") { Task { await model.retry() } }
                .accessibilityIdentifier("quickSet.retry")
        }
    }

    @ViewBuilder
    private func row(for category: CategorySnapshot, isSelected: Bool) -> some View {
        let identifier = "quickSet.row.\(category.builtInKey ?? category.id.uuidString)"
        if model.isEditable {
            Button { Task { await model.toggle(category.id) } } label: {
                QuickSetRowLabel(category: category, isSelected: isSelected)
            }
            // A button's label is tinted by default; names read as plain text, like the other lists.
            .foregroundStyle(.primary)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier(identifier)
        } else {
            // A card without its own set only previews the default set, so nothing here can be tapped.
            QuickSetRowLabel(category: category, isSelected: nil)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(identifier)
        }
    }
}

/// A category's icon and name, with a check mark or plus when the row can be toggled.
private struct QuickSetRowLabel: View {
    let category: CategorySnapshot
    /// Nil when the row is a read-only preview.
    let isSelected: Bool?

    var body: some View {
        HStack(spacing: 12) {
            CategoryIconView(symbolName: category.symbolName, colorToken: category.colorToken)
            Text(category.name)
            Spacer()
            if let isSelected {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle")
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
    }
}
