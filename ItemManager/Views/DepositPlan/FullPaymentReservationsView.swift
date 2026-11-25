import SwiftUI

struct FullPaymentReservationsView: View {
    let clothings: [Clothing]
    let searchText: String
    let filterConfig: ClothingFilterService.FilterConfig
    let sortOption: SortOption
    let preferredBrandID: String
    let displayMode: DepositDisplayMode
    let onSelectClothing: (Clothing) -> Void

    private var visibleReservations: [Clothing] {
        let reservations = ClothingFilterService.filter(clothings.filter { !$0.isDeleted }, config: filterConfig)
        let searchResults = searchText.isEmpty ? reservations : ClothingSearchService(clothings: reservations).search(query: searchText)
        if sortOption == .brand {
            return ClothingFilterService.sortByBrand(searchResults, preferredBrandID: preferredBrandID)
        }
        return searchResults.sorted(using: sortOption.sortDescriptors)
    }

    var body: some View {
        let reservations = visibleReservations
        if reservations.isEmpty {
            ContentUnavailableView("暂无预约数据".appLocalized, systemImage: "creditcard")
        } else {
            ScrollView {
                LazyVStack(spacing: 16) {
                    ForEach(reservations) { clothing in
                        Button {
                            onSelectClothing(clothing)
                        } label: {
                            if displayMode == .simple {
                                SimpleDepositItemRow(clothing: clothing)
                            } else {
                                DepositItemRow(clothing: clothing)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
                .padding(.top, 10)
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("wardrobe.fullPaymentReservations")
        }
    }
}
