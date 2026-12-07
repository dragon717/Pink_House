import Foundation

/// 目录仍用带版型后缀的尺码标签，旧版目录和已保存的尺码引用可以原样读取。
public enum CatalogSizeLength: String, CaseIterable, Codable, Sendable {
    case long, short

    public var title: String { self == .long ? "长款" : "短款" }
    public var sizeTitle: String { self == .long ? "长款尺码" : "短款尺码" }

    public static func match(_ value: String) -> Self? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = text.last, last == ")" || last == "）",
              let start = text.lastIndex(where: { $0 == "(" || $0 == "（" }) else { return nil }
        switch text[text.index(after: start)..<text.index(before: text.endIndex)]
            .trimmingCharacters(in: .whitespacesAndNewlines) {
        case "长", "长款": return .long
        case "短", "短款": return .short
        default: return nil
        }
    }

    public func qualify(_ label: String) -> String {
        if Self.match(label) == self { return label }
        let base = Self.baseLabel(label)
        return base + (self == .long ? "（长）" : "（短）")
    }

    public static func baseLabel(_ label: String) -> String {
        guard match(label) != nil,
              let start = label.lastIndex(where: { $0 == "(" || $0 == "（" }) else { return label }
        return label[..<start].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func groups(in labels: [String]) -> [Self] {
        let represented = Set(labels.compactMap(match))
        return allCases.filter(represented.contains)
    }

    public func labels(in labels: [String]) -> [String] {
        labels.filter { Self.match($0) == self }
    }

    public static func selectionLength(color: String?, variantLabels: [String],
                                       chartLabels: [String]) -> Self? {
        if let color, let length = match(color) { return length }
        let offered = groups(in: variantLabels)
        if !offered.isEmpty { return offered.count == 1 ? offered.first : nil }
        let measured = groups(in: chartLabels)
        return measured.count == 1 ? measured.first : nil
    }

    /// 返回目录中实际发布的规格拼写，避免选了尺码却找不到对应的颜色规格。
    public static func sellableSizes(color: String, chartLabels: [String], variantLabels: [String]) -> [String] {
        let measured = groups(in: chartLabels)
        let length = selectionLength(color: color, variantLabels: variantLabels, chartLabels: chartLabels)
        guard let length else {
            return measured.isEmpty && groups(in: variantLabels).isEmpty ? chartLabels : variantLabels
        }

        let available = variantLabels.filter { match($0).map { $0 == length } ?? true }
        let chartSizes = measured.isEmpty ? chartLabels : length.labels(in: chartLabels)
        guard !variantLabels.isEmpty else { return chartSizes }
        var remaining = available
        let ordered = chartSizes.compactMap { size -> String? in
            guard let index = remaining.firstIndex(where: { baseLabel($0) == baseLabel(size) }) else { return nil }
            return remaining.remove(at: index)
        }
        return ordered + remaining
    }

    public struct TableSection: Identifiable {
        public var id: CatalogSizeLength? { length }
        public let length: CatalogSizeLength?
        public let columns: [String]
        public let rows: [CatalogSizeRow]
        public let sizesAreInColumns: Bool
    }

    /// 发布包可把尺码写在行或列。按对应轴切分，并保留未标版型的原始测量。
    public static func tableSections(_ chart: CatalogSizeChart, sizesAreInColumns: Bool) -> [TableSection] {
        var labels = sizesAreInColumns ? chart.columns : chart.rows.map(\.label)
        // 表格已有独立行标签，旧包重复写入的首列表头不占测量值的位置。
        if sizesAreInColumns, let first = labels.first, CatalogChartTextSyntax.isLabelColumn(first) {
            labels.removeFirst()
        }
        let lengths = groups(in: labels)
        guard !lengths.isEmpty else {
            return [TableSection(length: nil, columns: chart.columns, rows: chart.rows,
                                 sizesAreInColumns: sizesAreInColumns)]
        }
        return (lengths.map(Optional.some) + [nil]).compactMap { length in
            let indices = labels.indices.filter { match(labels[$0]) == length }
            guard !indices.isEmpty else { return nil }
            if sizesAreInColumns {
                let columns = indices.map { baseLabel(labels[$0]) }
                let rows = chart.rows.map { row in
                    CatalogSizeRow(label: row.label, values: indices.map {
                        row.values.indices.contains($0) ? row.values[$0] : nil
                    })
                }
                return TableSection(length: length, columns: columns, rows: rows, sizesAreInColumns: true)
            }
            let rows = indices.map { index in
                CatalogSizeRow(label: baseLabel(labels[index]), values: chart.rows[index].values)
            }
            return TableSection(length: length, columns: chart.columns, rows: rows, sizesAreInColumns: false)
        }
    }
}
