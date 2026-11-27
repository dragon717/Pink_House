import Foundation
import SwiftData

extension ClothingField {
    var optionKeyPath: ReferenceWritableKeyPath<Clothing, String> {
        switch self {
        case .types: \.types
        case .colors: \.colors
        case .sizes: \.sizes
        case .length: \.length
        case .condition: \.physicalCondition
        case .accessories: \.accessories
        }
    }

    var allowsMultipleOptions: Bool { self != .length && self != .condition }

    func storedOptions(in value: String) -> [String] {
        if allowsMultipleOptions { return StringHelper.extractItems(from: value) }
        return value.isEmpty ? [] : [value]
    }

    func replacingOption(_ option: String, with replacement: String?, in value: String) -> String {
        if allowsMultipleOptions {
            return StringHelper.updateStringList(original: value, oldItem: option, newItem: replacement)
        }
        return value == option ? replacement ?? "" : value
    }

    func validOptionName(_ input: String) -> String? {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !name.isEmpty else { return nil }
        if allowsMultipleOptions, name.contains(",") || name.contains("，") { return nil }
        return name
    }

    var managementConfiguration: (title: String, label: String, systemImage: String) {
        switch self {
        case .types: ("类型管理", "类型 (Types)", "tshirt")
        case .colors: ("颜色管理", "颜色 (Colors)", "paintpalette")
        case .sizes: ("尺码管理", "尺码 (Sizes)", "ruler")
        case .length: ("衣长管理", "衣长 (Length)", "arrow.up.and.down")
        case .condition: ("状况管理", "状况 (Condition)", "star")
        case .accessories: ("小物管理", "小物 (Accessories)", "bag")
        }
    }
}

// 独立小物的名称是选项推荐来源。改选项时记录显示名称，保留独立小物本身。
struct WardrobeAccessorySuggestions: RawRepresentable {
    static let storageKey = "wardrobe.accessorySuggestionNames"
    private var names: [String: String] = [:]

    init() {}

    init?(rawValue: String) {
        guard let names = try? JSONDecoder().decode([String: String].self, from: Data(rawValue.utf8)) else { return nil }
        self.names = names
    }

    var rawValue: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(names) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    func options(for clothing: Clothing) -> [String] {
        sourceNames(for: clothing).map { names[$0] ?? $0 }.filter { !$0.isEmpty }
    }

    mutating func replace(_ option: String, with replacement: String?, for clothings: [Clothing]) {
        let sources = Set(clothings.flatMap { sourceNames(for: $0) })
        for source in sources where (names[source] ?? source) == option {
            names[source] = replacement == source ? nil : replacement ?? ""
        }
    }

    private func sourceNames(for clothing: Clothing) -> [String] {
        guard clothing.types.contains("小物") else { return [] }
        // 推荐项按衣物编辑的保存规则拆分，选中后和已保存的小物属性使用同一名称。
        return CommaSeparatedTokens.parse(clothing.name.replacingOccurrences(of: "，", with: ","))
            .map { $0.uppercased() }
    }
}

enum WardrobeFieldOptions {
    static func options(for field: ClothingField, in clothing: Clothing, suggestions: WardrobeAccessorySuggestions) -> [String] {
        var options = field.storedOptions(in: clothing[keyPath: field.optionKeyPath])
        if field == .accessories {
            options.append(contentsOf: suggestions.options(for: clothing))
        }
        return options
    }

    static func update(
        _ option: String,
        with replacement: String?,
        field: ClothingField,
        suggestions: WardrobeAccessorySuggestions,
        context: ModelContext
    ) throws -> WardrobeAccessorySuggestions {
        guard field != .condition, replacement != option else { return suggestions }
        let keyPath = field.optionKeyPath
        let clothings = try context.fetch(FetchDescriptor<Clothing>())
        var updatedSuggestions = suggestions
        if field == .accessories {
            updatedSuggestions.replace(option, with: replacement, for: clothings)
        }
        var previous: [(clothing: Clothing, value: String, updatedAt: Date, lastModified: Date)] = []
        let now = Date()
        // 回收站的记录也更新，恢复衣物时不会带回旧选项。
        for clothing in clothings {
            let current = clothing[keyPath: keyPath]
            let updated = field.replacingOption(option, with: replacement, in: current)
            guard updated != current else { continue }
            previous.append((clothing, current, clothing.updatedAt, clothing.lastModified))
            clothing[keyPath: keyPath] = updated
            clothing.updatedAt = now
            clothing.lastModified = now
        }
        if !previous.isEmpty {
            do {
                try context.save()
            } catch {
                for entry in previous {
                    entry.clothing[keyPath: keyPath] = entry.value
                    entry.clothing.updatedAt = entry.updatedAt
                    entry.clothing.lastModified = entry.lastModified
                }
                throw error
            }
        }
        return updatedSuggestions
    }
}
