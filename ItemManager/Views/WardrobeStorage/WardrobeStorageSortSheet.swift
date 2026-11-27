import SwiftUI

struct WardrobeStorageSortSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var destinations: [WardrobeStorageDestination]
    let onSave: ([String]) -> Void

    init(destinations: [WardrobeStorageDestination], onSave: @escaping ([String]) -> Void) {
        _destinations = State(initialValue: destinations)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(destinations) { cabinet in
                    HStack(spacing: 12) {
                        WardrobeStorageIcon(kind: cabinet.icon, size: 40, imageFile: cabinet.iconImageFile)
                            .accessibilityHidden(true)
                        Text(cabinet.title.appLocalized)
                    }
                    .accessibilityIdentifier("storage.sort.cabinet.\(cabinet.id)")
                }
                .onMove { destinations.move(fromOffsets: $0, toOffset: $1) }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background { LiquidBackground(themeSkinWallpaperContext: .wardrobe) }
            .navigationTitle("调整顺序".appLocalized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消".appLocalized) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存".appLocalized) {
                        onSave(destinations.map(\.id))
                        dismiss()
                    }
                    .accessibilityIdentifier("storage.sort.save")
                }
            }
        }
    }
}
