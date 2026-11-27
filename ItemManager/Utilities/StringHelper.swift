//
//  StringHelper.swift
//  ItemManager
//
//  Created by 少女心愿 Dev on 1/20/26.
//

import Foundation

struct StringHelper {
    /// 更新逗号分隔的字符串列表
    /// - Parameters:
    ///   - original: 原始字符串（如 "A, B, C"）
    ///   - oldItem: 要修改/删除的项（如 "B"）
    ///   - newItem: 新的项（如 "D"）。如果为 nil，则表示删除。
    /// - Returns: 更新后的字符串
    static func updateStringList(original: String, oldItem: String, newItem: String?) -> String {
        let items = extractItems(from: original)
        guard items.contains(oldItem) else { return original }
        var addedReplacement = false
        let updated = items.compactMap { item -> String? in
            guard let value = item == oldItem ? newItem : item else { return nil }
            if value == newItem {
                guard !addedReplacement else { return nil }
                addedReplacement = true
            }
            return value
        }
        return CommaSeparatedTokens.join(updated)
    }
    
    /// 获取逗号分隔字符串中的所有独立项
    static func extractItems(from text: String) -> [String] {
        CommaSeparatedTokens.parse(text)
    }
}
