import SwiftUI

struct ClothingFilterOptions {
    struct NamedOption: Identifiable, Equatable {
        let id: UUID
        let name: String
    }

    var tags: [NamedOption] = []
    var brands: [NamedOption] = []
    var fields: [ClothingField: [String]] = [:]
}

struct ClothingFilterMenu: View {
    @Binding var filterConfig: ClothingFilterService.FilterConfig
    let options: ClothingFilterOptions

    var body: some View {
        Menu {
            statusMenu
            namedMenu("标签", icon: "tag", options: options.tags, emptyName: "无标签",
                      emptyID: ClothingFilterService.noTagUUID, selection: $filterConfig.selectedTagIDs)
            namedMenu("品牌", icon: "bag", options: options.brands, emptyName: "无品牌",
                      emptyID: ClothingFilterService.noBrandUUID, selection: $filterConfig.selectedBrandIDs)
            ForEach(ClothingField.allCases) { field in fieldMenu(field) }
            if filterConfig.isActive {
                Button("清除筛选".appLocalized, systemImage: "xmark.circle", role: .destructive) {
                    filterConfig = .init()
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .symbolVariant(filterConfig.isActive ? .fill : .none)
                .accessibilityLabel("筛选".appLocalized)
        }
    }

    private var statusMenu: some View {
        Menu {
            ForEach(DepositStatusFilter.allCases) { status in
                Button {
                    filterConfig.depositStatusFilter = status
                } label: {
                    checkmarkLabel(status.displayName, selected: filterConfig.depositStatusFilter == status)
                }
            }
        } label: {
            let status = filterConfig.depositStatusFilter
            Label(status == .all ? "状态".appLocalized : status.displayName, systemImage: status.iconName)
        }
    }

    private func namedMenu(_ name: String, icon: String, options: [ClothingFilterOptions.NamedOption],
                           emptyName: String, emptyID: UUID, selection: Binding<Set<UUID>>) -> some View {
        let rows = [.init(id: emptyID, name: emptyName.appLocalized)] + options
        let selectedName = rows.first { selection.wrappedValue.contains($0.id) }?.name
        return Menu {
            Button("清除筛选".appLocalized, systemImage: "xmark.circle", role: .destructive) {
                selection.wrappedValue.removeAll()
            }
            ForEach(rows) { row in
                Button {
                    selection.wrappedValue = selection.wrappedValue.contains(row.id) ? [] : [row.id]
                } label: {
                    checkmarkLabel(row.name, selected: selection.wrappedValue.contains(row.id))
                }
            }
        } label: {
            Label(selectedName ?? name.appLocalized, systemImage: icon)
        }
    }

    private func checkmarkLabel(_ title: String, selected: Bool) -> some View {
        HStack {
            Text(title)
            if selected { Image(systemName: "checkmark") }
        }
    }

    private func fieldMenu(_ field: ClothingField) -> some View {
        let marker: String
        let selection: Binding<Set<String>>
        switch field {
        case .types: (marker, selection) = (ClothingFilterService.noTypeMarker, $filterConfig.selectedTypes)
        case .colors: (marker, selection) = (ClothingFilterService.noColorMarker, $filterConfig.selectedColors)
        case .sizes: (marker, selection) = (ClothingFilterService.noSizeMarker, $filterConfig.selectedSizes)
        case .length: (marker, selection) = (ClothingFilterService.noLengthMarker, $filterConfig.selectedLengths)
        case .condition: (marker, selection) = (ClothingFilterService.noConditionMarker, $filterConfig.selectedConditions)
        case .accessories: (marker, selection) = (ClothingFilterService.noAccessoryMarker, $filterConfig.selectedAccessories)
        }
        return FilterSubmenuView(field: field, options: options.fields[field] ?? [],
                                 noValueMarker: marker, selection: selection, trackWardrobePerformance: false)
    }
}

struct FilterSubmenuView: View, Equatable {
    let field: ClothingField
    let options: [String]
    let noValueMarker: String
    @Binding var selection: Set<String>
    var trackWardrobePerformance = true

    static func == (lhs: FilterSubmenuView, rhs: FilterSubmenuView) -> Bool {
        lhs.field == rhs.field &&
            lhs.options == rhs.options &&
            lhs.noValueMarker == rhs.noValueMarker &&
            lhs.selection == rhs.selection &&
            lhs.trackWardrobePerformance == rhs.trackWardrobePerformance
    }

    var body: some View {
        // menu-perf: wardrobe reusable string filter submenu
        Menu {
            if trackWardrobePerformance {
                let _ = MenuPerfSignpost.menuContent("wardrobe.filter.\(field.rawValue)")
            }
            Button(role: .destructive) {
                selection.removeAll()
            } label: {
                Label("清除筛选".appLocalized, systemImage: "xmark.circle")
            }

            if field != .condition {
                Button {
                    if selection.contains(noValueMarker) {
                        selection.remove(noValueMarker)
                    } else {
                        selection.removeAll()
                        selection.insert(noValueMarker)
                    }
                } label: {
                    HStack {
                        Text(emptyDisplayName.appLocalized)
                        if selection.contains(noValueMarker) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }

            ForEach(options, id: \.self) { value in
                Button {
                    if selection.contains(value) {
                        selection.remove(value)
                    } else {
                        selection.removeAll()
                        selection.insert(value)
                    }
                } label: {
                    HStack {
                        Text(value)
                        if selection.contains(value) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Label(selectedDisplayName ?? field.displayName, systemImage: selection.isEmpty ? iconName : selectedIconName)
        }
    }

    private var selectedDisplayName: String? {
        guard let value = selection.first else { return nil }
        return value == noValueMarker ? emptyDisplayName.appLocalized : value
    }

    private var emptyDisplayName: String {
        switch field {
        case .types: return "无类型"
        case .colors: return "无颜色"
        case .sizes: return "无尺码"
        case .length: return "无衣长"
        case .condition: return "无状况"
        case .accessories: return "无小物"
        }
    }

    private var iconName: String {
        switch field {
        case .types: return "tshirt"
        case .colors: return "paintpalette"
        case .sizes: return "ruler"
        case .length: return "arrow.up.and.down"
        case .condition: return "sparkles"
        case .accessories: return "crown"
        }
    }

    private var selectedIconName: String {
        switch field {
        case .types: return "tshirt.fill"
        case .colors: return "paintpalette.fill"
        case .sizes: return "ruler.fill"
        case .length: return "arrow.up.and.down.circle.fill"
        case .condition: return "sparkles"
        case .accessories: return "crown.fill"
        }
    }
}
