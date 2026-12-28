import ExpenseCore
import SwiftUI

/// The filters as one row of three capsule menus: period, card and category (requirements 28.1 to 28.7).
/// Each shows what is selected, so the row doubles as the summary of what the screen below it shows.
/// One `OverviewFilterModel` decides everything and is shared by the screens that use the row; this view
/// only presents it. Each menu holds an inline picker, so iOS puts a checkmark on the current choice.
/// When the capsules do not fit side by side (large text), the same row scrolls sideways.
struct FilterRow: View {
    @Bindable var model: OverviewFilterModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { menus }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { menus }
            }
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
                .font(TextRole.eyebrow.font)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        // A control's title: the row detail's size, in the menu's own tint.
        .font(TextRole.rowDetail.font)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        // At least 44 points tall, the smallest comfortable tap target (requirement 28.4).
        .frame(minHeight: 44)
        .background(.fill.tertiary, in: .capsule)
        .contentShape(.capsule)
        .foregroundStyle(.primary)
    }
}
