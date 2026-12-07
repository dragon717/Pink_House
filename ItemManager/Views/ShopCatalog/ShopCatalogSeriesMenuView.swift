import SwiftUI

// MARK: - 系列点菜式选购页（V1.3）
//
//  系列对外只保留一条主链路（系列详情页的合并大卡 → 本页）：整卡进入后
//  按品类（JSK / KC / 小物 / 包…）分区列出全部单品，明码标价、各带商品照；
//  勾选任意单品后，可一次确认分别入橱，也可合并加入。
//  规格图文绑定：选中某个配色规格时，该行展示区同步切换为该规格绑定的照片
//  （variant.imageAssetID；未绑定规格图的沿用商品首图）。
//
//  V1.3 商品卡片合并 + 双价展示（2026-09-22）：
//    · 同款不同色（仅颜色词差异）合并为一张卡片，卡片内颜色 chips 切换
//    · 价格双阶段：预约期间默认按预约价加入；预约结束且现货/预约双价并存时
//      卡片上同时展示两价，用户自选按哪种价格加入（默认现货）

struct ShopCatalogSeriesMenuView: View {
    @ObservedObject var store: ShopCatalogStore
    let seriesID: String

    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    @State private var checked: Set<ShopCatalogWardrobeColorChoice> = []
    @State private var expandedColorCardID: String?
    /// 当前预览的配色独立于入橱勾选。
    @State private var selectedColor: [String: String] = [:]
    @State private var selectedSize: [ShopCatalogWardrobeColorChoice: String] = [:]
    /// 合并卡片内当前激活的单品（cardKey → productID）
    @State private var activeProductByCard: [String: String] = [:]
    /// 用户自选的加购价格口径（预约结束后双价并存的卡片可改；缺省走阶段默认）
    @State private var priceChoiceBySelection: [ShopCatalogWardrobeColorChoice: ShopCatalogCardPriceChoice] = [:]
    @State private var showsMerge = false
    @State private var individualAddition: ShopCatalogWardrobeIndividualAddition?
    /// 大图预览：正在查看的单品（点击行内缩略图弹出，关闭即返回原页面）
    @State private var viewerProduct: CatalogProduct?

    private var series: CatalogSeries? { store.seriesForPurchase(id: seriesID) }
    private var products: [CatalogProduct] { store.products(inSeries: seriesID) }
    typealias CardGroup = ShopCatalogBrowseIndex.CardGroup

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackground(themeSkinWallpaperContext: .timeHall)
                    .ignoresSafeArea()
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if let series {
                            ShopCatalogSeriesScheduleDisclosure(series: series,
                                anchor: store.scheduleAnchor(inSeries: seriesID))
                        }
                        ForEach(store.menuSections(inSeries: seriesID)) { section in
                            Section {
                                ForEach(section.groups) { group in menuItemRow(group) }
                            } header: {
                                categoryHeader(section.id, count: section.count)
                            }
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 96)
                }
            }
            .navigationTitle(series?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { selectionBar }
            .sheet(isPresented: $showsMerge) {
                NavigationStack {
                    ShopCatalogWardrobeMergeView(
                        selectedProductIDs: checkedProducts.map(\.id),
                        priceChoices: checkedPriceChoices,
                        colorChoices: checkedChoices,
                        sizeByColorChoice: checkedSizes,
                        store: store
                    ) { _ in
                        checked = []
                    }
                }
                .presentationDetents([.large])
            }
            .sheet(item: $individualAddition) { addition in
                ShopCatalogWardrobeIndividualAdditionView(
                    addition: addition,
                    store: store,
                    priceChoices: checkedPriceChoices,
                    colorChoices: checkedChoices,
                    sizeByColorChoice: checkedSizes
                ) { productIDs in
                    let savedIDs = Set(productIDs)
                    checked = checked.filter { !savedIDs.contains($0.productID) }
                }
                .presentationDetents([.large])
            }
            .fullScreenCover(item: $viewerProduct) { product in
                ShopCatalogImageViewer(references: viewerReferences(for: product),
                                       startIndex: viewerStartIndex(for: product))
            }

        }
    }

    // MARK: 合并卡片分组（同款不同色 → 一张卡）

    /// 卡片当前激活的单品（默认第一个颜色）
    private func activeProduct(of group: CardGroup) -> CatalogProduct? {
        if let id = activeProductByCard[group.id],
           let p = group.products.first(where: { $0.id == id }) {
            return p
        }
        return group.products.first
    }

    // MARK: 价格阶段与加购口径

    /// 卡片所处的销售阶段（决定价格展示与加购默认口径）
    private func cardPricePhase(for product: CatalogProduct, archive: CatalogPriceArchive) -> ShopCatalogCardPricePhase {
        let reservationOpen = store.saleEvents(forProduct: product.id).contains {
            $0.type == .reservation && store.windowStatus(of: $0) == .open
        }
        return ShopCatalogCardPricePhase.of(
            stockPrice: archive.currentStockPrice,
            reservationPrice: archive.currentReservationPrice,
            reservationOpen: reservationOpen || (archive.usesColorPrice
                && ShopCatalogWardrobeEntryPolicy.purchasePhase(
                    for: product.id, series: store.seriesForPurchase(id: product.seriesID), store: store
                ) == .reservationActive)
        )
    }

    private func priceSelection(for product: CatalogProduct, color: String?) -> ShopCatalogWardrobeColorChoice {
        .init(productID: product.id, color: product.pricesByColor == nil ? nil : color)
    }

    private func effectiveChoice(for product: CatalogProduct, color: String?,
                                 archive: CatalogPriceArchive) -> ShopCatalogCardPriceChoice {
        let phase = cardPricePhase(for: product, archive: archive)
        let chosen = priceChoiceBySelection[priceSelection(for: product, color: color)] ?? phase.defaultChoice
        if archive.usesColorPrice {
            if chosen == .stock && archive.currentStockPrice == nil && archive.currentReservationPrice != nil {
                return .reservation
            }
            if chosen == .reservation && archive.currentReservationPrice == nil { return .stock }
        } else if chosen == .reservation && archive.reservation == nil {
            return .stock
        }
        return chosen
    }

    private func displayPrice(for product: CatalogProduct, color: String?, archive: CatalogPriceArchive) -> Decimal? {
        switch effectiveChoice(for: product, color: color, archive: archive) {
        case .reservation:
            return archive.currentReservationPrice
        case .stock:
            return archive.currentStockPrice ?? archive.historicalReservationPrice
        }
    }

    private func colorChoices(for product: CatalogProduct) -> [ShopCatalogWardrobeColorChoice] {
        ShopCatalogWardrobeColorChoice.options(for: product, colors: store.colors(forProduct: product.id))
    }

    private func previewChoice(for product: CatalogProduct) -> ShopCatalogWardrobeColorChoice {
        let choices = colorChoices(for: product)
        return choices.first { $0.color == selectedColor[product.id] } ?? choices[0]
    }

    // MARK: 尺码选择（V1.4：选择区补充尺码维度）

    /// 实际生效的尺码：用户已选优先，否则取第一个可选尺码
    private func effectiveSize(for product: CatalogProduct, choice: ShopCatalogWardrobeColorChoice) -> String? {
        let options = store.sizeRun(forProduct: product.id, color: choice.color)
        if let chosen = selectedSize[choice], options.contains(chosen) { return chosen }
        return options.first
    }

    // MARK: 品类分区

    private func categoryHeader(_ category: String, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(category.appLocalized)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(themeManager.primaryTextColor)
            Text("\(count) 件")
                .font(.caption)
                .foregroundStyle(themeManager.tertiaryTextColor)
            Spacer()
        }
        .padding(.horizontal, 4)
    }

    // MARK: 商品卡片行（照片 + 双价 + 颜色切换 + 勾选）

    @ViewBuilder
    private func menuItemRow(_ group: CardGroup) -> some View {
        if let p = activeProduct(of: group) {
            let choices = group.products.flatMap { colorChoices(for: $0) }
            VStack(alignment: .leading, spacing: 10) {
                productRow(group, product: p, choices: choices)
                if expandedColorCardID == group.id, choices.count > 1 {
                    colorSelectionPanel(group, choices: choices)
                }
            }
            .padding(10)
            .themeSkinSectionCard(cornerRadius: 14)
        }
    }

    private func productRow(_ group: CardGroup, product p: CatalogProduct,
                            choices: [ShopCatalogWardrobeColorChoice]) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                // 黑屏根因修复（2026-09-24）：无图商品的 references 为空数组，
                // 查看器会渲染成纯黑 +「1 / 0」——无图时不再打开大图预览
                //（缩略图本身已是占位图，无图可放大）
                if !viewerReferences(for: p).isEmpty {
                    viewerProduct = p
                }
            } label: {
                ShopCatalogProductThumbnail(reference: imageReference(for: p),
                                            width: 96, cornerRadius: 10, store: store)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看大图")

            VStack(alignment: .leading, spacing: 6) {
                NavigationLink {
                    ShopCatalogProductView(productID: p.id, store: store,
                                           initialColor: previewChoice(for: p).color)
                } label: {
                    HStack(spacing: 4) {
                        // 标题 = 款式名（与商品详情页同一句话；内外一致口径 2026-09-23）。
                        // 之前「多色走款名 / 单色走整名」正是内外不一致的根源。
                        if let title = ShopCatalogTitleResolver.title(products: group.products) {
                            ShopCatalogProductTitleLabel(
                                title: title,
                                textColor: themeManager.primaryTextColor,
                                annotationColor: themeManager.tertiaryTextColor,
                                lineLimit: 2)
                        } else {
                            Text(p.name)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(themeManager.primaryTextColor)
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(themeManager.tertiaryTextColor)
                    }
                }
                .buttonStyle(.plain)

                priceLine(p)
                if choices.count > 1 {
                    colorChips(group, choices: choices, preview: previewChoice(for: p))
                } else if let color = choices.first?.color {
                    ShopCatalogColorChip(label: color, unselectedColor: themeManager.secondaryTextColor)
                }
                sizeChips(p)
            }

            Spacer(minLength: 0)

            if choices.count > 1 {
                colorSelectionButton(group, choices: choices)
            } else if let choice = choices.first {
                checkCircle(choice)
            }
        }
    }

    /// 尺码选择 chips（V1.4）：来自尺码表行标签（S / M…）。
    /// 2026-09-24 需求：**只要有尺码就显示**（原条件 `count > 1` 会把单尺码商品
    /// —— 均码 / F / 单一数字码 —— 的尺码信息整行藏掉）；尺码值本身不做任何
    /// 内容判断或过滤，S / M / L / XL / XXL / 均码 / 数字码一律原样展示。
    @ViewBuilder
    private func sizeChips(_ p: CatalogProduct) -> some View {
        let choice = previewChoice(for: p)
        let options = store.sizeRun(forProduct: p.id, color: choice.color)
        let length = store.sizeLength(forProduct: p.id, color: choice.color)
        if !options.isEmpty {
            let selected = effectiveSize(for: p, choice: choice)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text((length?.sizeTitle ?? "尺码").appLocalized)
                        .font(.system(size: 10))
                        .foregroundStyle(themeManager.tertiaryTextColor)
                    ForEach(options, id: \.self) { size in
                        let isSelected = size == selected
                        Button {
                            selectedSize[choice] = size
                        } label: {
                            Text((length == nil ? size : CatalogSizeLength.baseLabel(size)).appLocalized)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? .white : themeManager.secondaryTextColor)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(isSelected ? Color.pink : Color.secondary.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    /// 明码标价（V1.4 双价阶段）：
    ///   · 双价并存（无论预约窗口状态）：现货 / 预约 chips 用户自选（默认走阶段口径）
    ///   · 仅单侧价格：按所存口径明码标价
    @ViewBuilder
    private func priceLine(_ p: CatalogProduct) -> some View {
        let color = previewChoice(for: p).color
        let archive = store.priceArchive(forProduct: p.id, color: color)
        let phase = cardPricePhase(for: p, archive: archive)
        let currency = archive.usesColorPrice ? archive.currentCurrency : nil
        HStack(spacing: 6) {
            switch phase {
            case .noPrice:
                Text("价格待补充")
                    .font(.system(size: 13))
                    .foregroundStyle(themeManager.secondaryTextColor)
            case .reservationOnly:
                priceText(label: "预约", price: archive.currentReservationPrice, currency: currency, emphasized: true)
            case .spotOnly:
                priceText(label: "现货", price: archive.currentStockPrice, currency: currency, emphasized: false)
            case .reservationOpen:
                // V1.4：双价并存即开放自选（默认按阶段口径 = 预约价）；仅预约价时明码标价
                if archive.currentStockPrice != nil {
                    priceChoiceChips(p, color: color, archive: archive)
                } else {
                    priceText(label: "预约", price: archive.currentReservationPrice, currency: currency, emphasized: true)
                }
            case .chooseAfterEnded:
                priceChoiceChips(p, color: color, archive: archive)
            }
            statusTag(p)
            Spacer(minLength: 0)
        }
    }

    private func priceText(label: String, price: Decimal?, currency: CatalogCurrency?,
                           emphasized: Bool, muted: Bool = false) -> some View {
        Group {
            if let price {
                Text("\(label) \(ShopCatalogFormat.price(price, currency: currency))")
                    .font(.system(size: 13, weight: emphasized ? .semibold : .regular))
                    .foregroundStyle(muted
                                     ? themeManager.secondaryTextColor
                                     : (emphasized ? themeManager.accentTextColor : themeManager.primaryTextColor))
            }
        }
    }

    /// 预约结束后双价自选 chips（默认现货）
    private func priceChoiceChips(_ p: CatalogProduct, color: String?, archive: CatalogPriceArchive) -> some View {
        let selected = effectiveChoice(for: p, color: color, archive: archive)
        let selection = priceSelection(for: p, color: color)
        let currency = archive.usesColorPrice ? archive.currentCurrency : nil
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                priceChoiceChip(selection,
                                choice: .stock,
                                title: "现货 \(ShopCatalogFormat.price(archive.currentStockPrice ?? 0, currency: currency))",
                                isSelected: selected == .stock)
                priceChoiceChip(selection,
                                choice: .reservation,
                                title: "预约 \(ShopCatalogFormat.price(archive.currentReservationPrice ?? 0, currency: currency))",
                                isSelected: selected == .reservation)
            }
        }
    }

    private func priceChoiceChip(_ selection: ShopCatalogWardrobeColorChoice, choice: ShopCatalogCardPriceChoice,
                                 title: String, isSelected: Bool) -> some View {
        Button {
            priceChoiceBySelection[selection] = choice
        } label: {
            Text(title.appLocalized)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .white : themeManager.secondaryTextColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(isSelected ? Color.pink : Color.secondary.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    private func colorChips(_ group: CardGroup, choices: [ShopCatalogWardrobeColorChoice],
                            preview: ShopCatalogWardrobeColorChoice) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(choices, id: \.self) { choice in
                    Button {
                        activeProductByCard[group.id] = choice.productID
                        selectedColor[choice.productID] = choice.color
                    } label: {
                        HStack(spacing: 2) {
                            if checked.contains(choice) {
                                Image(systemName: "checkmark")
                                    .font(.caption2)
                                    .foregroundStyle(themeManager.accentTextColor)
                            }
                            ShopCatalogColorChip(label: colorLabel(for: choice), isSelected: choice == preview,
                                                 unselectedColor: themeManager.secondaryTextColor)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func colorLabel(for choice: ShopCatalogWardrobeColorChoice) -> String {
        choice.color ?? store.product(id: choice.productID)?.name ?? ""
    }

    /// 规格图文绑定：选中配色 → 该规格绑定的照片；未绑定/未选 → 商品首图
    private func imageReference(for p: CatalogProduct) -> String? {
        let variants = store.variants(forProduct: p.id)
        if let color = previewChoice(for: p).color,
           let bound = variants.first(where: { $0.color == color })?.imageAssetID {
            return store.asset(id: bound)?.originalURL ?? bound
        }
        guard let first = p.images.first else { return nil }
        return store.asset(id: first)?.originalURL ?? first
    }

    /// 大图预览：该单品全部商品照（与缩略图同一解析口径）
    private func viewerReferences(for p: CatalogProduct) -> [String] {
        p.images.map { store.asset(id: $0)?.originalURL ?? $0 }
    }

    /// 大图预览起始页 = 缩略图当前展示的那张（选中配色绑定的照片），缺省首页
    private func viewerStartIndex(for p: CatalogProduct) -> Int {
        guard let current = imageReference(for: p) else { return 0 }
        let refs = viewerReferences(for: p)
        return refs.firstIndex(of: current) ?? 0
    }

    // MARK: 勾选与底部操作条

    private func colorSelectionButton(_ group: CardGroup, choices: [ShopCatalogWardrobeColorChoice]) -> some View {
        let selectedCount = choices.count(where: checked.contains)
        let isExpanded = expandedColorCardID == group.id
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                expandedColorCardID = isExpanded ? nil : group.id
            }
        } label: {
            HStack(spacing: 4) {
                Text(selectedCount > 0 ? "\(selectedCount)/\(choices.count)" : "配色".appLocalized)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(themeManager.accentTextColor.opacity(selectedCount > 0 ? 0.17 : 0.08), in: Capsule())
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(themeManager.accentTextColor)
        .accessibilityLabel("配色".appLocalized)
        .accessibilityValue("\(selectedCount)/\(choices.count)")
        .accessibilityIdentifier("catalog.wardrobe.colors")
    }

    private func colorSelectionPanel(_ group: CardGroup, choices: [ShopCatalogWardrobeColorChoice]) -> some View {
        let selectedCount = choices.count(where: checked.contains)
        let allSelected = selectedCount == choices.count
        let byLength = Dictionary(grouping: choices) {
            store.sizeLength(forProduct: $0.productID, color: $0.color)
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("配色".appLocalized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(themeManager.primaryTextColor)
                Spacer()
                Button {
                    if allSelected { checked.subtract(choices) } else { checked.formUnion(choices) }
                } label: {
                    Text((allSelected ? "取消全选" : "全选").appLocalized)
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(themeManager.accentTextColor)
            }
            ForEach(CatalogSizeLength.allCases.map(Optional.some) + [nil], id: \.self) { length in
                if let choices = byLength[length] {
                    if let length {
                        Text(length.title.appLocalized)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(themeManager.secondaryTextColor)
                    }
                    colorSelectionGrid(group, choices: choices, length: length)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private func colorSelectionGrid(_ group: CardGroup, choices: [ShopCatalogWardrobeColorChoice],
                                    length: CatalogSizeLength?) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
            ForEach(choices, id: \.self) { choice in
                let isSelected = checked.contains(choice)
                Button {
                    if isSelected {
                        checked.remove(choice)
                    } else {
                        checked.insert(choice)
                        activeProductByCard[group.id] = choice.productID
                        selectedColor[choice.productID] = choice.color
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(themeManager.accentTextColor)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text((length == nil ? colorLabel(for: choice)
                                    : CatalogSizeLength.baseLabel(colorLabel(for: choice))).appLocalized)
                                .foregroundStyle(themeManager.primaryTextColor)
                            if let product = store.product(id: choice.productID), product.pricesByColor != nil {
                                let archive = store.priceArchive(forProduct: product.id, color: choice.color)
                                if let price = displayPrice(for: product, color: choice.color, archive: archive) {
                                    Text(ShopCatalogFormat.price(price, currency: archive.currentCurrency))
                                        .font(.caption)
                                        .foregroundStyle(themeManager.secondaryTextColor)
                                }
                            }
                        }
                    }
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(themeManager.accentTextColor.opacity(isSelected ? 0.16 : 0.04),
                                in: RoundedRectangle(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(themeManager.accentTextColor.opacity(isSelected ? 0.55 : 0.2))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private func checkCircle(_ choice: ShopCatalogWardrobeColorChoice) -> some View {
        let isChecked = checked.contains(choice)
        return Button {
            if isChecked {
                checked.remove(choice)
            } else {
                checked.insert(choice)
            }
        } label: {
            ZStack {
                Circle()
                    .fill(isChecked ? Color.pink : Color.white.opacity(0.85))
                    .frame(width: 28, height: 28)
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                if isChecked {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(colorLabel(for: choice).appLocalized)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
        .padding(.top, 2)
    }

    private var selectionBar: some View {
        let choices = checkedChoices
        let canMerge = canMergeCheckedChoices
        return VStack(spacing: 10) {
            HStack {
                Text("已选 \(choices.count) 件")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(themeManager.primaryTextColor)
                Spacer()
                if !choices.isEmpty {
                    Text("合计约 \(checkedTotalText)")
                        .font(.caption)
                        .foregroundStyle(themeManager.secondaryTextColor)
                }
            }
            HStack(spacing: 12) {
                Button {
                    guard !checkedProducts.isEmpty else { return }
                    individualAddition = .init(productIDs: checkedProducts.map(\.id))
                } label: {
                    Text("加入衣橱".appLocalized)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(choices.isEmpty ? Color.gray.opacity(0.5) : Color.pink))
                }
                .accessibilityIdentifier("catalog.wardrobe.individual")
                Button {
                    guard canMergeCheckedChoices else { return }
                    showsMerge = true
                } label: {
                    Text("合并加入".appLocalized)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(canMerge ? themeManager.accentTextColor : themeManager.tertiaryTextColor)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(themeManager.accentTextColor.opacity(0.12)))
                }
                .disabled(!canMerge)
                .accessibilityIdentifier("catalog.wardrobe.merge")
            }
            .buttonStyle(.plain)
            .disabled(choices.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    private var checkedProducts: [CatalogProduct] {
        let ids = Set(checkedChoices.map(\.productID))
        return products.filter { ids.contains($0.id) }
    }

    private var checkedChoices: [ShopCatalogWardrobeColorChoice] {
        guard !checked.isEmpty else { return [] }
        let ids = Set(checked.map(\.productID))
        return products.filter { ids.contains($0.id) }
            .flatMap { colorChoices(for: $0) }
            .filter(checked.contains)
    }

    private var checkedPriceChoices: [ShopCatalogWardrobeColorChoice: ShopCatalogCardPriceChoice] {
        checkedChoices.reduce(into: [:]) { prices, choice in
            guard let product = store.product(id: choice.productID) else { return }
            let archive = store.priceArchive(forProduct: product.id, color: choice.color)
            prices[choice] = effectiveChoice(for: product, color: choice.color, archive: archive)
        }
    }

    private var checkedSizes: [ShopCatalogWardrobeColorChoice: String] {
        checkedChoices.reduce(into: [:]) { sizes, choice in
            if let product = store.product(id: choice.productID) {
                sizes[choice] = effectiveSize(for: product, choice: choice)
            }
        }
    }

    private var canMergeCheckedChoices: Bool {
        let groups = Dictionary(grouping: checkedChoices, by: \.productID)
        return !groups.isEmpty && checkedProducts.allSatisfy {
            ShopCatalogWardrobeCategory.isPrimary($0.category) || (groups[$0.id]?.count ?? 0) <= 1
        }
    }

    /// 勾选合计（按生效价格口径：现货价 / 预约价；缺价计 0）
    private var checkedTotalText: String {
        let choices = checkedChoices
        let scoped = choices.contains { store.product(id: $0.productID)?.pricesByColor != nil }
        let amounts = choices.compactMap { choice -> CatalogMoney? in
            guard let product = store.product(id: choice.productID) else { return nil }
            let archive = store.priceArchive(forProduct: choice.productID, color: choice.color)
            guard let amount = displayPrice(for: product, color: choice.color, archive: archive) else { return nil }
            return CatalogMoney(amount: amount, currency: archive.currentCurrency ?? .unknown)
        }
        return ShopCatalogFormat.priceTotal(amounts, showsCurrency: scoped)
    }

    @ViewBuilder
    private func statusTag(_ p: CatalogProduct) -> some View {
        let events = store.saleEvents(forProduct: p.id)
        if let active = events.first(where: { store.windowStatus(of: $0) == .open }) {
            tag(text: active.type == .reservation ? "预约中" : "现货中")
        } else if let upcoming = events.first(where: { store.windowStatus(of: $0) == .upcoming }) {
            tag(text: "即将开始")
        }
    }

    private func tag(text: String) -> some View {
        Text(text.appLocalized)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(themeManager.accentTextColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(themeManager.accentTextColor.opacity(0.1)))
    }
}
