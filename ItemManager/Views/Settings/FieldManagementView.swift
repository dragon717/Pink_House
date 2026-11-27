//
//  FieldManagementView.swift
//  ItemManager
//
//  Created by 少女心愿 Dev on 1/20/26.
//

import SwiftUI
import SwiftData

struct FieldManagementView: View {
    let field: ClothingField

    @Query(filter: #Predicate<Clothing> { $0.deletedAt == nil }) private var clothings: [Clothing]
    @State private var optionEdit = WardrobeFieldOptionEdit()
    @AppStorage(WardrobeAccessorySuggestions.storageKey) private var suggestions = WardrobeAccessorySuggestions()

    private var options: [String] {
        if field == .condition { return ClothingCondition.options }
        return Set(clothings.flatMap { WardrobeFieldOptions.options(for: field, in: $0, suggestions: suggestions) })
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var body: some View {
        List(options, id: \.self) { option in
            HStack {
                Text(field == .condition ? option.appLocalized : option)
                Spacer()
                if field != .condition {
                    WardrobeFieldOptionButtons(option: option, edit: $optionEdit)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background { LiquidBackground() }
        .navigationTitle(field.managementConfiguration.title.appLocalized)
        .modifier(WardrobeFieldOptionAlerts(field: field, edit: $optionEdit))
    }
}

struct WardrobeFieldOptionEdit {
    var option = ""
    var replacement = ""
    var showingRename = false
    var showingDelete = false
}

struct WardrobeFieldOptionButtons: View {
    let option: String
    @Binding var edit: WardrobeFieldOptionEdit

    var body: some View {
        Button {
            edit = WardrobeFieldOptionEdit(option: option, replacement: option, showingRename: true)
        } label: {
            Image(systemName: "pencil")
                .foregroundStyle(.blue)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("编辑".appLocalized + " " + option)
        .accessibilityIdentifier("wardrobe.field.option.rename.\(option)")

        Button(role: .destructive) {
            edit = WardrobeFieldOptionEdit(option: option, showingDelete: true)
        } label: {
            Image(systemName: "trash")
                .foregroundStyle(.red)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("删除".appLocalized + " " + option)
        .accessibilityIdentifier("wardrobe.field.option.delete.\(option)")
    }
}

struct WardrobeFieldOptionAlerts: ViewModifier {
    let field: ClothingField
    @Binding var edit: WardrobeFieldOptionEdit
    var onUpdate: (String, String?) -> Void = { _, _ in }

    @Environment(\.modelContext) private var modelContext
    @AppStorage(WardrobeAccessorySuggestions.storageKey) private var suggestions = WardrobeAccessorySuggestions()

    func body(content: Content) -> some View {
        content
            .alert("重命名".appLocalized, isPresented: $edit.showingRename) {
                TextField("新名称".appLocalized, text: $edit.replacement)
                Button("取消".appLocalized, role: .cancel) { }
                Button("保存".appLocalized) {
                    if let name = field.validOptionName(edit.replacement) {
                        update(edit.option, with: name)
                    }
                }
                .disabled(field.validOptionName(edit.replacement) == nil || field.validOptionName(edit.replacement) == edit.option)
            }
            .alert("删除".appLocalized, isPresented: $edit.showingDelete) {
                Button("取消".appLocalized, role: .cancel) { }
                Button("删除".appLocalized, role: .destructive) {
                    update(edit.option, with: nil)
                }
            } message: {
                Text("确定要删除“%@”吗？\n删除后，所有商品中的该属性将被移除，但商品本身会保留。".appLocalized(edit.option))
            }
    }

    private func update(_ option: String, with replacement: String?) {
        do {
            let updated = try WardrobeFieldOptions.update(option, with: replacement, field: field,
                                                         suggestions: suggestions, context: modelContext)
            if updated.rawValue != suggestions.rawValue { suggestions = updated }
            onUpdate(option, replacement)
            ToastManager.shared.showSuccess("保存成功".appLocalized)
        } catch {
            ToastManager.shared.showError((replacement == nil ? "删除失败" : "保存失败").appLocalized)
        }
    }
}
