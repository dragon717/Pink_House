import SwiftUI
import SwiftData

struct WardrobeStorageDrawer: View {
    @Binding var filterConfig: ClothingFilterService.FilterConfig
    let filterOptions: ClothingFilterOptions
    @Query private var clothings: [Clothing]
    @Environment(ThemeManager.self) private var themeManager
    @ObservedObject private var themeSkinManager = ThemeSkinManager.shared
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @State private var storageSettings = WardrobeStorageSettings.shared
    @State private var showingSort = false
    @State private var showingCabinetEditor = false
    @State private var editingCabinet: WardrobeStorageCustomCabinet?
    @State private var cabinetToDelete: WardrobeStorageCustomCabinet?
    @State private var pendingDestination: WardrobeStorageDestination?
    let onClose: () -> Void
    let onSelect: (WardrobeStorageDestination) -> Void

    private var palette: WardrobeStoragePalette {
        .themed(themeManager, skin: themeSkinManager.activeProduct, scheme: colorScheme, contrast: contrast)
    }

    var body: some View {
        let palette = self.palette
        let filtered = filterConfig.isActive ? ClothingFilterService.filter(clothings, config: filterConfig) : clothings
        let summaries = WardrobeStorageInventory.summaries(clothings: filtered, customCabinets: storageSettings.cabinets)
        let destinations = storageSettings.destinations
        GeometryReader { geometry in
            let width = min(330, geometry.size.width * 0.80)
            ZStack(alignment: .trailing) {
                Color.black.opacity(0.28)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onClose)
                    .accessibilityLabel("关闭收纳柜".appLocalized)
                    .accessibilityAddTraits(.isButton)
                VStack(spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("我的收纳柜".appLocalized)
                                .font(.system(size: 23, weight: .semibold, design: .serif))
                            Text("把喜欢的，都好好收起来".appLocalized)
                                .font(.system(size: 12)).foregroundStyle(palette.secondary.color)
                        }
                        Spacer(minLength: 8)
                        ClothingFilterMenu(filterConfig: $filterConfig, options: filterOptions)
                            .buttonStyle(.plain)
                            .foregroundStyle(palette.primary.color)
                            .frame(width: 44, height: 44)
                            .background(.thinMaterial, in: Circle())
                            .accessibilityIdentifier("storage.filter")
                        Button(action: onClose) {
                            Image(systemName: "xmark").font(.system(size: 14, weight: .medium))
                                .frame(width: 44, height: 44)
                                .background(.thinMaterial, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("关闭收纳柜".appLocalized)
                        .accessibilityIdentifier("storage.close")
                    }
                    .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 18)
                    .background(palette.label.color)
                    Button { showingSort = true } label: {
                        Label("排序".appLocalized, systemImage: "arrow.up.arrow.down")
                            .font(.subheadline.weight(.medium))
                            .frame(minHeight: 44)
                            .padding(.horizontal, 8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.primary.color)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 20)
                    .accessibilityIdentifier("storage.sort.open")
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(destinations) { category in
                                let summary = summaries[category.id] ?? .init()
                                Button { onSelect(category) } label: {
                                    HStack(spacing: 16) {
                                        WardrobeStorageIcon(destination: category, size: 45)
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(category.title.appLocalized).font(.system(size: 17, weight: .medium))
                                            Text("\(summary.quantity)" + category.category.unit.appLocalized + (summary.statusCount > 0 ? " · \(summary.statusCount)条状态记录" : ""))
                                                .font(.system(size: 12)).foregroundStyle(palette.secondary.color)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(palette.accent.color)
                                    }
                                    .padding(.horizontal, 18).padding(.vertical, 16)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(category.id == WardrobeStorageCategory.shoes.rawValue ? palette.selected.color : palette.label.color, in: RoundedRectangle(cornerRadius: 19))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 19)
                                            .strokeBorder(palette.accent.color.opacity(category.id == WardrobeStorageCategory.shoes.rawValue ? 0.24 : 0.10), lineWidth: 1)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("storage.category.\(category.id)")
                                .contextMenu {
                                    if let cabinet = storageSettings.cabinets.first(where: { $0.id == category.customID }) {
                                        Button("编辑柜子".appLocalized, systemImage: "pencil") {
                                            editingCabinet = cabinet; showingCabinetEditor = true
                                        }
                                        Button("删除柜子".appLocalized, systemImage: "trash", role: .destructive) {
                                            cabinetToDelete = cabinet
                                        }
                                    }
                                }
                            }
                            Button { editingCabinet = nil; showingCabinetEditor = true } label: {
                                HStack(spacing: 16) {
                                    Image(systemName: "plus").font(.system(size: 20, weight: .medium)).frame(width: 45, height: 45)
                                    Text("添加柜子".appLocalized).font(.system(size: 16, weight: .medium))
                                    Spacer()
                                }
                                .foregroundStyle(palette.accent.color)
                                .padding(.horizontal, 18).padding(.vertical, 8)
                                .background(palette.label.color, in: RoundedRectangle(cornerRadius: 19))
                                .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(palette.accent.color.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("storage.cabinet.add")
                        }
                        .padding(.horizontal, 18).padding(.bottom, 20)
                    }
                    .accessibilityIdentifier("storage.drawer.cabinets")
                    Text("收藏生活中的每一份美好".appLocalized)
                        .font(.system(size: 13, weight: .light, design: .serif))
                        .foregroundStyle(palette.secondary.color).padding(12)
                        .background(palette.label.color, in: RoundedRectangle(cornerRadius: 10)).padding(.bottom, 10)
                }
                .frame(width: width)
                .frame(maxHeight: .infinity)
                .background { CardBackgroundView(cornerRadius: 30, surfaceColor: palette.themeSkinCardColor) }
                .background { LiquidBackground(themeSkinWallpaperContext: .wardrobe) }
                .overlay(alignment: .leading) {
                    Rectangle().fill(palette.accent.color.opacity(0.15)).frame(width: 1)
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 26))
                .shadow(color: .black.opacity(0.18), radius: 18, x: -8)
                .modifier(WardrobeStorageDrawerDrag(width: width, onClose: onClose))
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .wardrobeStorageAppearance(palette)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .modifier(WardrobeStorageDeleteAlert(cabinet: $cabinetToDelete))
        .sheet(isPresented: $showingSort) {
            WardrobeStorageSortSheet(items: storageSettings.destinations, title: "调整顺序".appLocalized,
                                     saveIdentifier: "storage.sort.save", onSave: storageSettings.setDestinationOrder) { cabinet in
                HStack(spacing: 12) {
                    WardrobeStorageIcon(destination: cabinet, size: 40)
                        .accessibilityHidden(true)
                    Text(cabinet.title.appLocalized)
                }
                .accessibilityIdentifier("storage.sort.cabinet.\(cabinet.id)")
            }
        }
        .sheet(isPresented: $showingCabinetEditor, onDismiss: {
            if let destination = pendingDestination { pendingDestination = nil; onSelect(destination) }
        }) {
            WardrobeStorageCabinetEditor(cabinet: editingCabinet) { pendingDestination = $0 }
        }
    }
}

private struct WardrobeStorageDrawerDrag: ViewModifier {
    let width: CGFloat
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .simultaneousGesture(DragGesture(minimumDistance: 18)
                .onChanged { value in
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.3 else { return }
                    offset = max(0, value.translation.width)
                }
                .onEnded { value in
                    if abs(value.translation.width) > abs(value.translation.height) * 1.3 &&
                        (value.translation.width > width * 0.28 || value.predictedEndTranslation.width > width * 0.55) {
                        onClose()
                    } else {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { offset = 0 }
                    }
                })
    }
}
