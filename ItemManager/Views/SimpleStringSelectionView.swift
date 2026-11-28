//
//  SimpleStringSelectionView.swift
//  ItemManager
//
//  Created by 少女心愿 Dev on 1/31/26.
//

import SwiftUI
import SwiftData

struct SimpleStringSelectionView: View {
    let field: ClothingField
    @Binding var selection: String
    let onDismiss: () -> Void
    @Query(filter: #Predicate<Clothing> { $0.deletedAt == nil }) private var clothings: [Clothing]
    @AppStorage(WardrobeAccessorySuggestions.storageKey) private var suggestions = WardrobeAccessorySuggestions()

    @State private var selectedItems: Set<String>
    @State private var newItemName: String = ""
    @State private var isAddingNew: Bool = false
    @State private var searchText: String = ""
    @State private var optionEdit = WardrobeFieldOptionEdit()

    init(field: ClothingField, selection: Binding<String>, onDismiss: @escaping () -> Void) {
        self.field = field
        self.onDismiss = onDismiss
        _selection = selection
        _selectedItems = State(initialValue: Set(field.storedOptions(in: selection.wrappedValue)))
    }

    private var options: Set<String> {
        Set(clothings.flatMap { WardrobeFieldOptions.options(for: field, in: $0, suggestions: suggestions) })
            .union(field.storedOptions(in: selection))
            .union(selectedItems)
    }

    private func displayOptions(from all: Set<String>) -> [String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = query.isEmpty
            ? all
            : all.filter { $0.localizedStandardContains(query) }

        // 已选置顶；其余按当前语言字典序（中文按拼音/笔画等系统标准）
        let selected = filtered
            .filter { selectedItems.contains($0) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let rest = filtered
            .filter { !selectedItems.contains($0) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return selected + rest
    }

    var body: some View {
        let options = options
        let visibleOptions = displayOptions(from: options)
        NavigationStack {
            List {
                Section {
                    if isAddingNew {
                        HStack {
                            TextField("新选项".appLocalized, text: $newItemName)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit {
                                    addNewItem()
                                }

                            Button("添加".appLocalized) {
                                addNewItem()
                            }
                            .disabled(field.validOptionName(newItemName) == nil)
                        }
                    } else {
                        Button {
                            isAddingNew = true
                        } label: {
                            Label("添加新选项".appLocalized, systemImage: "plus.circle.fill")
                                .foregroundStyle(.blue)
                        }
                    }
                }

                Section {
                    if visibleOptions.isEmpty {
                        Text(options.isEmpty ? "暂无选项".appLocalized : "无匹配选项".appLocalized)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(visibleOptions, id: \.self) { option in
                            let isSelected = selectedItems.contains(option)
                            Button {
                                toggleSelection(option)
                            } label: {
                                HStack {
                                    Text(option)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark").foregroundStyle(.blue)
                                    }
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            .accessibilityIdentifier("wardrobe.field.option.\(option)")
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    optionEdit = WardrobeFieldOptionEdit(option: option, showingDelete: true)
                                } label: {
                                    Label("删除".appLocalized, systemImage: "trash")
                                }
                                .accessibilityIdentifier("wardrobe.field.option.delete.\(option)")

                                Button {
                                    optionEdit = WardrobeFieldOptionEdit(option: option, replacement: option, showingRename: true)
                                } label: {
                                    Label("编辑".appLocalized, systemImage: "pencil")
                                }
                                .tint(.orange)
                                .accessibilityIdentifier("wardrobe.field.option.rename.\(option)")
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: Text("搜索".appLocalized))
            .navigationTitle("选择%@".appLocalized(field.displayName))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消".appLocalized) {
                        onDismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("完成".appLocalized) {
                        saveSelection()
                        onDismiss()
                    }
                }
            }
            .modifier(WardrobeFieldOptionAlerts(field: field, edit: $optionEdit, onUpdate: applyOptionChange))
        }
    }

    private func toggleSelection(_ option: String) {
        if field.allowsMultipleOptions {
            if selectedItems.contains(option) {
                selectedItems.remove(option)
            } else {
                selectedItems.insert(option)
            }
        } else {
            selectedItems = [option]
        }
    }

    private func addNewItem() {
        guard let name = field.validOptionName(newItemName) else { return }
        toggleSelection(name)
        newItemName = ""
        isAddingNew = false
        searchText = ""
    }

    private func applyOptionChange(_ option: String, replacement: String?) {
        let updated = field.replacingOption(option, with: replacement, in: selection)
        if updated != selection { selection = updated }
        if selectedItems.remove(option) != nil, let replacement {
            selectedItems.insert(replacement)
        }
        searchText = ""
    }

    private func saveSelection() {
        let result: String
        if field.allowsMultipleOptions {
            result = CommaSeparatedTokens.joinPreservingOrder(
                previous: field.storedOptions(in: selection),
                selected: selectedItems
            )
        } else {
            result = selectedItems.first ?? ""
        }
        if result != selection { selection = result }
    }
}
