import SwiftUI

struct WardrobeStorageSortSheet<Item: Identifiable, Row: View>: View {
    @Environment(\.dismiss) private var dismiss
    @State private var items: [Item]
    let title: String
    let saveIdentifier: String
    let onSave: ([Item.ID]) -> Void
    let row: (Item) -> Row

    init(items: [Item], title: String, saveIdentifier: String, onSave: @escaping ([Item.ID]) -> Void,
         @ViewBuilder row: @escaping (Item) -> Row) {
        _items = State(initialValue: items)
        self.title = title
        self.saveIdentifier = saveIdentifier
        self.onSave = onSave
        self.row = row
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(items, content: row)
                    .onMove { items.move(fromOffsets: $0, toOffset: $1) }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background { LiquidBackground(themeSkinWallpaperContext: .wardrobe) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消".appLocalized) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存".appLocalized) {
                        onSave(items.map(\.id))
                        dismiss()
                    }
                    .accessibilityIdentifier(saveIdentifier)
                }
            }
        }
    }
}
