import ExpenseCore
import SwiftUI

/// Settings > Quick categories > one set: the default set, or one card's own set.
struct QuickSetEditorScreen: View {
    let title: String
    @State private var model: QuickSetEditorModel

    init(title: String, store: any QuickSetStoring, target: QuickSetTarget) {
        self.title = title
        _model = State(initialValue: QuickSetEditorModel(store: store, target: target))
    }

    var body: some View {
        List {
            QuickSetEditorSections(model: model)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quickSet.editor")
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem {
                if model.isEditable {
                    EditButton()
                        .accessibilityIdentifier("quickSet.edit")
                }
            }
        }
        .task { await model.observe() }
    }
}
