import XCTest
@testable import SharedCatalog

final class CatalogSizeLengthTests: XCTestCase {
    func testTaggedLabelsAndLegacyColorNamesKeepTheirSpelling() {
        XCTAssertEqual(CatalogSizeLength.match("灰蓝绿 ( 长款 ) "), .long)
        XCTAssertEqual(CatalogSizeLength.match("米灰色（短）"), .short)
        XCTAssertNil(CatalogSizeLength.match("青草（雾面）"))
        XCTAssertEqual(CatalogSizeLength.long.qualify("S (长款)"), "S (长款)")
        XCTAssertEqual(CatalogSizeLength.short.qualify("灰蓝绿（长）"), "灰蓝绿（短）")
    }

    func testShoppingRespectsBothLengthAndPublishedSizeSubset() {
        let labels = ["S（长）", "M（长）", "S（短）", "M（短）"]
        func sizes(_ color: String, _ selected: [String]) -> [String] {
            CatalogSizeLength.sellableSizes(color: color, chartLabels: labels, variantLabels: selected)
        }
        XCTAssertEqual(sizes("灰蓝绿（长）", labels), ["S（长）", "M（长）"])
        XCTAssertEqual(sizes("灰蓝绿（短）", ["M（短）"]), ["M（短）"])
        XCTAssertEqual(sizes("灰蓝绿", ["M（长）"]), ["M（长）"])
        XCTAssertEqual(CatalogSizeLength.sellableSizes(color: "蓝色", chartLabels: ["S", "M"],
                                                       variantLabels: ["M"]), ["S", "M"])
    }

    func testLegacyLengthColorsExposeOnlyTheirOwnPublishedSizes() {
        let chart = ["S", "M", "短"]
        XCTAssertEqual(CatalogSizeLength.sellableSizes(color: "奶白色（长）", chartLabels: chart,
                                                       variantLabels: ["S", "M"]), ["S", "M"])
        XCTAssertEqual(CatalogSizeLength.sellableSizes(color: "奶白色（短）", chartLabels: chart,
                                                       variantLabels: ["M"]), ["M"])
    }

    func testMixedLabelsKeepPublishedIdentifiersAndRejectOppositeLength() {
        let chart = ["S（长）", "M（长）", "S（短）", "M（短）"]
        XCTAssertEqual(CatalogSizeLength.sellableSizes(color: "黑色（短）", chartLabels: chart,
                                                       variantLabels: ["M", "S (短款)", "S（长）"]),
                       ["S (短款)", "M"])
        XCTAssertEqual(CatalogSizeLength.sellableSizes(color: "黑色（短）", chartLabels: ["S（长）"],
                                                       variantLabels: []), [])
    }

    func testLengthTablesSeparateMeasurementsForBothChartOrientations() {
        let withSizeRows = CatalogSizeChart(id: "rows", productID: "op", columns: ["裙长"],
            rows: [.init(label: "S（短）", values: ["90"]), .init(label: "S（长）", values: ["105"]),
                   .init(label: "备注", values: ["以实物为准"])])
        let rowTables = CatalogSizeLength.tableSections(withSizeRows, sizesAreInColumns: false)
        XCTAssertEqual(rowTables.map(\.length), [.long, .short, nil])
        XCTAssertEqual(rowTables.map { $0.rows[0].label }, ["S", "S", "备注"])
        XCTAssertEqual(rowTables.map { $0.rows[0].values[0] }, ["105", "90", "以实物为准"])

        let withSizeColumns = CatalogSizeChart(id: "columns", productID: "op",
            columns: ["尺码", "S（短）", "S（长）", "M（长）"],
            rows: [.init(label: "裙长", values: ["90", "105", "109"]),
                   .init(label: "腰围", values: ["66", "66"])])
        let columnTables = CatalogSizeLength.tableSections(withSizeColumns, sizesAreInColumns: true)
        XCTAssertEqual(columnTables.map(\.length), [.long, .short])
        XCTAssertEqual(columnTables.map(\.columns), [["S", "M"], ["S"]])
        XCTAssertEqual(columnTables.map { $0.rows[0].values }, [["105", "109"], ["90"]])
        XCTAssertEqual(columnTables[0].rows[1].values, ["66", nil])
    }

    func testLengthSuffixInMeasurementNameDoesNotSplitSizeRows() {
        let chart = CatalogSizeChart(id: "measurement", productID: "jsk",
            columns: ["后上身边(短)", "后上身边(长)"],
            rows: [.init(label: "S", values: ["29", "33"]), .init(label: "M", values: ["31", "35"])])
        let sections = CatalogSizeLength.tableSections(chart, sizesAreInColumns: false)
        XCTAssertEqual(sections.count, 1)
        XCTAssertNil(sections[0].length)
        XCTAssertEqual(sections[0].columns, chart.columns)
        XCTAssertEqual(sections[0].rows, chart.rows)
    }
}
