import XCTest
@testable import SharedCatalog

final class ShopCatalogColorPricesTests: XCTestCase {
    func testSelectedColorUsesOnlyItsCurrentPricesAndKeepsTimingHistory() throws {
        let legacyJSON = Data(#"{"id":"op","shopID":"shop","seriesID":"series","name":"长款","category":"OP"}"#.utf8)
        var product = try JSONDecoder().decode(CatalogProduct.self, from: legacyJSON)
        let end = Date(timeIntervalSince1970: 100)
        let history = CatalogSaleEvent(id: "old", productID: product.id, type: .reservation,
                                       price: 88, endAt: end, currency: .cny)
        let base = CatalogPriceArchive(events: [history])
        XCTAssertNil(product.pricesByColor)
        XCTAssertEqual(base.selectingColor("黑色", in: product).reservationPurchasePrice, 88)

        product.pricesByColor = [
            "黑色": .init(reservationPrice: 100, deposit: 30, balance: 70, currency: .cny),
            "白色": .init(stockPrice: 130, currency: .cny)
        ]
        product = try JSONDecoder().decode(CatalogProduct.self, from: JSONEncoder().encode(product))
        let black = base.selectingColor("黑色", in: product)
        XCTAssertEqual(black.reservationPurchasePrice, 100)
        XCTAssertEqual(black.currentDeposit, 30)
        XCTAssertEqual(black.currentBalance, 70)
        XCTAssertEqual(black.reservation?.endAt, end)
        let white = base.selectingColor("白色", in: product)
        XCTAssertNil(white.reservationPurchasePrice)
        XCTAssertEqual(white.currentStockPrice, 130)
        XCTAssertNil(base.selectingColor("其他颜色", in: product).currentReservationPrice)
        XCTAssertEqual(base.reservationPurchasePrice, 88)
    }
}
