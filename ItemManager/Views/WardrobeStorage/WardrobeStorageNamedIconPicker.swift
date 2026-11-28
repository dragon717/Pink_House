import SwiftData
import SwiftUI

struct WardrobeStorageTypeIconPicker: View {
    @Query(filter: #Predicate<Clothing> { $0.deletedAt == nil && !$0.isDeleted }) private var clothes: [Clothing]
    let selected: WardrobeStorageNamedIcon?
    let onSelect: (WardrobeStorageNamedIcon) -> Void

    var body: some View {
        WardrobeStorageNamedIconPicker(source: .type,
            names: clothes.flatMap { ClothingField.types.storedOptions(in: $0.types) },
            selected: selected, onSelect: onSelect)
    }
}

struct WardrobeStorageNamedIconPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.wardrobeStoragePalette) private var palette
    @State private var search = ""
    let source: WardrobeStorageNamedIcon.Source
    let names: [String]
    let selected: WardrobeStorageNamedIcon?
    let onSelect: (WardrobeStorageNamedIcon) -> Void

    var body: some View {
        let allOptions = WardrobeStorageNamedIcon.options(from: names, source: source)
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let visibleOptions = query.isEmpty ? allOptions : allOptions.filter { $0.name.localizedStandardContains(query) }
        List {
            if visibleOptions.isEmpty {
                Text((allOptions.isEmpty ? "暂无选项" : "无匹配选项").appLocalized)
                    .foregroundStyle(palette.secondary.color)
            }
            ForEach(visibleOptions) { option in
                Button {
                    onSelect(option)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        WardrobeStorageIcon(kind: .accessories, size: 43, selected: option == selected, namedIcon: option)
                        Text(option.name)
                        Spacer()
                        if option == selected {
                            Image(systemName: "checkmark").foregroundStyle(palette.accent.color)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == selected ? .isSelected : [])
                .accessibilityIdentifier("storage.custom.icon.named.\(option.id)")
            }
        }
        .scrollContentBackground(.hidden)
        .background { LiquidBackground(themeSkinWallpaperContext: .wardrobe) }
        .searchable(text: $search, prompt: Text("搜索".appLocalized))
        .navigationTitle("选择%@".appLocalized(source.title.appLocalized))
        .navigationBarTitleDisplayMode(.inline)
    }
}
