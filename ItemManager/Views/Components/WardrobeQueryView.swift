import SwiftUI
import SwiftData

struct WardrobeClothingRevision: Hashable {
    let id: UUID
    let updatedAt: Date
    let lastModified: Date
    let deletedAt: Date?
    let sortIndex: Int
    let reservationKind: ClothingReservationKind
}

struct WardrobeFilterNamedRevision: Hashable {
    let id: UUID
    let name: String
    let lastModified: Date
}

/// 查询可能为内容相同的结果重新分配数组。交互时只比较代数，不比较整份衣橱。
private final class WardrobeRevisionTracker {
    private(set) var rows: [WardrobeClothingRevision] = []
    private(set) var generation: UInt64 = 0

    func update(_ rows: [WardrobeClothingRevision]) {
        guard self.rows != rows else { return }
        self.rows = rows
        generation &+= 1
    }
}

/// SwiftData 变更在这里观察。子视图的滚动、勾选和拖动不会重新遍历所有模型版本。
struct WardrobeView: View {
    @State private var revisions = WardrobeRevisionTracker()
    @Binding var searchText: String
    @Binding var isSelectionMode: Bool
    @Binding var isEditing: Bool
    @Environment(\.isRoutePageActive) private var isRoutePageActive
    @Query private var clothings: [Clothing]
    @Query private var filterBrands: [Brand]
    @Query private var filterTags: [Tag]
    let onSelectClothing: (Clothing) -> Void
    let viewLayout: HomeView.ViewLayout
    let sortOption: SortOption

    // Filter properties
    let selectedTagIDs: Set<UUID>
    let selectedBrandIDs: Set<UUID>
    let selectedTypes: Set<String>
    let selectedColors: Set<String>
    let selectedSizes: Set<String>
    let selectedLengths: Set<String>
    let selectedConditions: Set<String>
    let selectedAccessories: Set<String>
    let depositStatusFilter: DepositStatusFilter

    // Filter Actions
    let filterDescription: String?
    let onClearFilter: (() -> Void)?

    init(searchText: Binding<String>,
         isSelectionMode: Binding<Bool>,
         isEditing: Binding<Bool>,
         sortOption: SortOption,
         viewLayout: HomeView.ViewLayout,
         selectedTagIDs: Set<UUID>,
         selectedBrandIDs: Set<UUID>,
         selectedTypes: Set<String>,
         selectedColors: Set<String>,
         selectedSizes: Set<String>,
         selectedLengths: Set<String>,
         selectedConditions: Set<String>,
         selectedAccessories: Set<String>,
         depositStatusFilter: DepositStatusFilter,
         filterDescription: String? = nil,
         onClearFilter: (() -> Void)? = nil,
         onSelectClothing: @escaping (Clothing) -> Void) {
        _searchText = searchText
        _isSelectionMode = isSelectionMode
        _isEditing = isEditing
        self.sortOption = sortOption
        var descriptor = FetchDescriptor<Clothing>(predicate: #Predicate<Clothing> { $0.deletedAt == nil },
                                                  sortBy: sortOption.sortDescriptors)
        descriptor.relationshipKeyPathsForPrefetching = [\Clothing.accessoryItems, \Clothing.brand, \Clothing.tags]
        _clothings = Query(descriptor)
        self.viewLayout = viewLayout
        self.selectedTagIDs = selectedTagIDs
        self.selectedBrandIDs = selectedBrandIDs
        self.selectedTypes = selectedTypes
        self.selectedColors = selectedColors
        self.selectedSizes = selectedSizes
        self.selectedLengths = selectedLengths
        self.selectedConditions = selectedConditions
        self.selectedAccessories = selectedAccessories
        self.depositStatusFilter = depositStatusFilter

        self.filterDescription = filterDescription
        self.onClearFilter = onClearFilter
        self.onSelectClothing = onSelectClothing
    }

    var body: some View {
        let activeClothings = isRoutePageActive ? clothings : []
        revisions.update(activeClothings.map {
            WardrobeClothingRevision(id: $0.id, updatedAt: $0.updatedAt, lastModified: $0.lastModified,
                deletedAt: $0.deletedAt, sortIndex: $0.sortIndex, reservationKind: $0.reservationKind)
        })
        return WardrobeContentView(searchText: $searchText, isSelectionMode: $isSelectionMode, isEditing: $isEditing,
            sortOption: sortOption, viewLayout: viewLayout, selectedTagIDs: selectedTagIDs,
            selectedBrandIDs: selectedBrandIDs, selectedTypes: selectedTypes, selectedColors: selectedColors,
            selectedSizes: selectedSizes, selectedLengths: selectedLengths, selectedConditions: selectedConditions,
            selectedAccessories: selectedAccessories, depositStatusFilter: depositStatusFilter,
            filterDescription: filterDescription, onClearFilter: onClearFilter,
            clothings: activeClothings, clothingRevisions: revisions.rows, sourceGeneration: revisions.generation,
            namedRevisions: isRoutePageActive ? filterBrands.map { WardrobeFilterNamedRevision(id: $0.id, name: $0.name, lastModified: $0.lastModified) }
                + filterTags.map { WardrobeFilterNamedRevision(id: $0.id, name: $0.name, lastModified: $0.lastModified) } : [],
            onSelectClothing: onSelectClothing)
    }
}
