import Foundation

/// 原顺序和多选分组只在数据或选择变化时建立。悬停只移动插入位置。
nonisolated struct WardrobeDragOrder<ID: Hashable>: RandomAccessCollection {
    let ids: [ID]
    private let positions: [ID: Int]
    private let selected: [Int]
    private let remaining: [Int]
    private let selectedPositions: [ID: Int]
    private let remainingPositions: [ID: Int]
    private var source: Int?
    private var insertion: Int?
    private var isGroup = false
    private var lastTarget: ID?

    init(ids: [ID], selection: Set<ID>) {
        self.ids = ids
        positions = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        if selection.count > 1 {
            selected = ids.indices.filter { selection.contains(ids[$0]) }
            remaining = ids.indices.filter { !selection.contains(ids[$0]) }
            selectedPositions = Dictionary(uniqueKeysWithValues: selected.enumerated().map { (ids[$1], $0) })
            remainingPositions = Dictionary(uniqueKeysWithValues: remaining.enumerated().map { (ids[$1], $0) })
        } else {
            selected = []
            remaining = []
            remainingPositions = [:]
            selectedPositions = [:]
        }
    }

    var startIndex: Int { ids.startIndex }
    var endIndex: Int { ids.endIndex }
    var hasMoved: Bool { insertion != nil }

    mutating func begin(_ id: ID, selection: Set<ID>) {
        source = positions[id]
        insertion = nil
        lastTarget = nil
        isGroup = selection.count > 1 && selection.contains(id)
        if isGroup && selection.count != selected.count { source = nil }
    }

    @discardableResult
    mutating func hover(over target: ID) -> Bool {
        guard let source, target != ids[source], target != lastTarget,
              let position = positions[target] else { return false }
        let destination: Int
        if isGroup {
            guard let remainingIndex = remainingPositions[target] else { return false }
            destination = remainingIndex
        } else {
            destination = projectedSingleIndex(position)
        }
        guard destination != insertion else { return false }
        insertion = destination
        lastTarget = target
        return true
    }

    private func projectedSingleIndex(_ index: Int) -> Int {
        guard let source, let insertion else { return index }
        if index == source { return insertion }
        if source < index && index <= insertion { return index - 1 }
        if insertion <= index && index < source { return index + 1 }
        return index
    }

    func position(of id: ID) -> Int? {
        guard let index = positions[id] else { return nil }
        guard isGroup, let insertion else { return projectedSingleIndex(index) }
        if let index = remainingPositions[id] {
            return index < insertion ? index : index + selected.count
        }
        return selectedPositions[id].map { insertion + $0 }
    }

    /// 松手时直接搬移原数据，省去逐件读 SwiftData ID 或从字典找回模型。
    func applying<Row>(to rows: [Row]) -> [Row] {
        precondition(rows.count == ids.count)
        guard let source, let insertion else { return rows }
        if !isGroup {
            guard source != insertion else { return rows }
            var reordered = rows
            let moving = reordered.remove(at: source)
            reordered.insert(moving, at: insertion)
            return reordered
        }
        var reordered: [Row] = []
        reordered.reserveCapacity(rows.count)
        for offset in remaining[..<insertion] { reordered.append(rows[offset]) }
        for offset in selected { reordered.append(rows[offset]) }
        for offset in remaining[insertion...] { reordered.append(rows[offset]) }
        return reordered
    }

    subscript(index: Int) -> ID {
        guard let source, let insertion else { return ids[index] }
        if isGroup {
            if index < insertion { return ids[remaining[index]] }
            if index < insertion + selected.count { return ids[selected[index - insertion]] }
            return ids[remaining[index - selected.count]]
        }
        if index == insertion { return ids[source] }
        if source <= index && index < insertion { return ids[index + 1] }
        if insertion < index && index <= source { return ids[index - 1] }
        return ids[index]
    }
}
