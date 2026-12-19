import ExpenseCore
import SwiftUI

/// The Overview's filters as three menus: period, card and category. Each shows what is selected, so
/// the bar doubles as the summary of what the Overview below it shows (requirements 13.1 and 14.1).
/// The model decides everything; this view only presents it.
struct OverviewFilterBar: View {
    @Bindable var model: OverviewFilterModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { menus }
            VStack(alignment: .leading, spacing: 8) { menus }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // A real container, so the menus' identifiers inside are kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview.filter")
        .sheet(isPresented: customRangeBinding) { CustomRangeSheet(model: model) }
    }

    @ViewBuilder
    private var menus: some View {
        periodMenu
        cardMenu
        categoryMenu
    }

    // MARK: - Period

    private var periodMenu: some View {
        Menu {
            Picker("overview.filter.period.label", selection: periodBinding) {
                ForEach(PeriodChoice.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
        } label: {
            FilterChipLabel(icon: { Image(systemName: "calendar") }, title: periodTitle)
        }
        .accessibilityLabel("overview.filter.period.label")
        .accessibilityValue(periodTitle)
        .accessibilityIdentifier("overview.filter.period")
    }

    private var periodTitle: Text {
        model.customRangeLabel.map { Text(verbatim: $0) } ?? Text(model.periodChoice.title)
    }

    private var periodBinding: Binding<PeriodChoice> {
        Binding(get: { model.periodChoice }, set: { model.select($0) })
    }

    private var customRangeBinding: Binding<Bool> {
        Binding(get: { model.isEditingCustomRange }, set: { if !$0 { model.cancelCustomRange() } })
    }

    // MARK: - Card

    private var cardMenu: some View {
        Menu {
            Picker("overview.filter.card.label", selection: cardBinding) {
                Text("overview.filter.card.all").tag(UUID?.none)
                ForEach(model.cards) { card in
                    Label(card.displayName, systemImage: CardStyle.symbolName).tag(UUID?.some(card.id))
                }
            }
        } label: {
            FilterChipLabel(
                icon: {
                    Image(systemName: CardStyle.symbolName)
                        .foregroundStyle(model.selectedCard.map { CategoryStyle.color(for: $0.colorToken) } ?? .secondary)
                },
                title: model.selectedCard.map { Text(verbatim: $0.displayName) } ?? Text("overview.filter.card.all")
            )
        }
        .accessibilityLabel("overview.filter.card.label")
        .accessibilityValue(model.selectedCard.map { Text(verbatim: $0.displayName) } ?? Text("overview.filter.card.all"))
        .accessibilityIdentifier("overview.filter.card")
    }

    private var cardBinding: Binding<UUID?> {
        Binding(get: { model.cardID }, set: { model.selectCard($0) })
    }

    // MARK: - Category

    private var categoryMenu: some View {
        Menu {
            Picker("overview.filter.category.label", selection: categoryBinding) {
                Text("overview.filter.category.all").tag(UUID?.none)
                ForEach(model.activeCategories) { categoryItem($0) }
                if !model.archivedCategories.isEmpty {
                    Section("overview.filter.category.archived") {
                        ForEach(model.archivedCategories) { categoryItem($0) }
                    }
                }
            }
        } label: {
            FilterChipLabel(
                icon: {
                    if let category = model.selectedCategory {
                        CategoryIconView(symbolName: category.symbolName, colorToken: category.colorToken, baseSize: 20)
                    } else {
                        Image(systemName: "square.grid.2x2").foregroundStyle(.secondary)
                    }
                },
                title: categoryTitle
            )
        }
        .accessibilityLabel("overview.filter.category.label")
        .accessibilityValue(categoryTitle)
        .accessibilityIdentifier("overview.filter.category")
    }

    private var categoryTitle: Text {
        model.selectedCategory.map { Text(verbatim: $0.name) } ?? Text("overview.filter.category.all")
    }

    private func categoryItem(_ category: CategorySnapshot) -> some View {
        Label(category.name, systemImage: category.symbolName).tag(UUID?.some(category.id))
    }

    private var categoryBinding: Binding<UUID?> {
        Binding(get: { model.categoryID }, set: { model.selectCategory($0) })
    }
}

/// One filter's button: an icon, the selected value and a chevron, on a capsule.
private struct FilterChipLabel<Icon: View>: View {
    let icon: Icon
    let title: Text

    init(@ViewBuilder icon: () -> Icon, title: Text) {
        self.icon = icon()
        self.title = title
    }

    var body: some View {
        HStack(spacing: 6) {
            icon.accessibilityHidden(true)
            title.lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.fill.tertiary, in: .capsule)
        .foregroundStyle(.primary)
    }
}
