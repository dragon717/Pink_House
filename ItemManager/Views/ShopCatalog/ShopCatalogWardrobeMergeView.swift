//
//  ShopCatalogWardrobeMergeView.swift
//  ItemManager
//
//  多选「加入少女衣橱」确认页（计划 §12 + 附录A 参考图6，P0）：
//    · 已选择的商品（N 件）缩略图 + 价格
//    · 请选择主衣物（radio，决定衣橱记录主类型，§20）
//    · 小物（checkbox，勾选写入现有「小物」栏，§21）
//    · 多件主衣物 → 默认建议拆成多条衣橱条目（§23），不报错阻断
//    · 本套实际入手总价 + 确认加入衣橱
//
//  视觉：沿用现有少女心愿风格（themeManager 令牌 + themeSkinSectionCard，
//  约束 1「不改变现有 UI，只扩展」）。
//

import SwiftUI
import SwiftData

struct ShopCatalogWardrobeMergeView: View {
    let selectedProductIDs: [String]
    /// 系列选购页传入各已选配色的价格口径；直接进入时按阶段取默认值。
    private let priceChoices: [ShopCatalogWardrobeColorChoice: ShopCatalogCardPriceChoice]
    private let colorChoicesByProduct: [String: [ShopCatalogWardrobeColorChoice]]
    private let allowsColorSelection: Bool
    @State private var selectedColors: Set<ShopCatalogWardrobeColorChoice>
    @State private var sizeByColorChoice: [ShopCatalogWardrobeColorChoice: String]
    /// 保存成功后通知调用方刷新勾选；成功反馈由统一入橱服务展示。
    var onFinished: (Int) -> Void
    let saveIndividually: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager
    @ObservedObject private var store = ShopCatalogStore.shared

    init(selectedProductIDs: [String], priceChoices: [ShopCatalogWardrobeColorChoice: ShopCatalogCardPriceChoice] = [:],
         colorChoices: [ShopCatalogWardrobeColorChoice] = [],
         sizeByColorChoice: [ShopCatalogWardrobeColorChoice: String] = [:],
         allowsColorSelection: Bool = false,
         store: ShopCatalogStore, saveIndividually: Bool = false,
         onFinished: @escaping (Int) -> Void) {
        self.selectedProductIDs = selectedProductIDs
        self.priceChoices = priceChoices
        var choices = Dictionary(grouping: colorChoices, by: \.productID)
        for id in selectedProductIDs where choices[id] == nil {
            choices[id] = [.init(productID: id, color: nil)]
        }
        self.colorChoicesByProduct = choices
        self.allowsColorSelection = allowsColorSelection
        _selectedColors = State(initialValue: Set(allowsColorSelection
            ? Array(colorChoices.prefix(1)) : choices.values.flatMap { $0 }))
        _sizeByColorChoice = State(initialValue: sizeByColorChoice)
        self.onFinished = onFinished
        self.saveIndividually = saveIndividually
        _store = ObservedObject(wrappedValue: store)
    }

    /// 默认第一件主衣物；小物不预选，保留用户每次勾选 / 取消的结果。
    @State private var selection = ShopCatalogWardrobeMergeSelection()
    /// 各单品选定的「加入方式」（2026-09-27 需求：所有入口统一在确认页按阶段选择）。
    /// 候选与默认都来自 `ShopCatalogWardrobeEntryPolicy`（与详情页弹窗同一份口径）。
    @State private var entryOptionByProduct: [String: ShopCatalogWardrobeEntryOption] = [:]
    @State private var sharedEntryOption: ShopCatalogWardrobeEntryOption?
    @State private var errorText: String?
    @State private var isInserting = false
    @State private var purchaseBatchSelection = ShopCatalogPurchaseBatchSelection()
    @State private var userNote = ""
    @State private var customFinalPaymentDates: [String: Date] = [:]
    @State private var sharedFinalPaymentDate: Date?

    private var reservationBatchBySeries: [String: String] { purchaseBatchSelection.selectedIDs }
    private var needsPurchaseBatchSelection: Bool {
        purchaseBatchSelection.requiresSelection(for: batchSeries)
    }

    // MARK: 加入方式（按阶段，与详情页弹窗同一口径）

    /// 该商品的购买阶段（唯一共享口径）+ 价格档案是否有两个价
    private func entryPhaseAndPrices(for productID: String, color: String? = nil)
        -> (phase: ShopCatalogPurchasePhase,
            hasReservationPrice: Bool,
            hasStockPrice: Bool) {
        let archive = store.priceArchive(forProduct: productID, color: color)
        let originalSeries = store.product(id: productID).flatMap { store.seriesForPurchase(id: $0.seriesID) }
        let series = originalSeries.flatMap {
            $0.paymentSchedule(batchID: reservationBatchBySeries[$0.id])
        } ?? originalSeries
        let phase = ShopCatalogWardrobeEntryPolicy.purchasePhase(
            for: productID, series: series, store: store, color: color)
        return (phase,
                (archive.currentReservationPrice ?? 0) > 0,
                (archive.currentStockPrice ?? 0) > 0)
    }

    /// 该商品在该阶段的「加入方式」候选（空 = 无可用价格档案，走现货兜底）
    private func entryCandidates(for productID: String) -> [ShopCatalogWardrobeEntryOption] {
        ShopCatalogWardrobeEntryPolicy.sharedEntryOptions(
            colorChoices(for: productID).map { entryCandidates(for: $0) })
    }

    private func entryCandidates(for choice: ShopCatalogWardrobeColorChoice) -> [ShopCatalogWardrobeEntryOption] {
        let info = entryPhaseAndPrices(for: choice.productID, color: choice.color)
        return ShopCatalogWardrobeEntryPolicy.options(
            phase: info.phase,
            hasReservationPrice: info.hasReservationPrice,
            hasStockPrice: info.hasStockPrice).filter { $0 != .wishlist }
    }

    /// 实际生效的加入方式：用户已选优先；尚未初始化（首帧渲染）时按阶段策略取
    private func effectiveEntryOption(for productID: String) -> ShopCatalogWardrobeEntryOption? {
        if let chosen = entryOptionByProduct[productID], entryCandidates(for: productID).contains(chosen) { return chosen }
        return initialEntryOption(for: productID)
    }

    private func initialEntryOption(for productID: String) -> ShopCatalogWardrobeEntryOption? {
        let candidates = entryCandidates(for: productID)
        let preferred = colorChoices(for: productID).first.flatMap { initialEntryOption(for: $0) }
        return preferred.flatMap { candidates.contains($0) ? $0 : nil } ?? candidates.first
    }

    private func initialEntryOption(for choice: ShopCatalogWardrobeColorChoice) -> ShopCatalogWardrobeEntryOption? {
        let info = entryPhaseAndPrices(for: choice.productID, color: choice.color)
        return ShopCatalogWardrobeEntryPolicy.mergeEntryInitialOption(
            preferredCardChoice: priceChoices[choice],
            phase: info.phase,
            hasReservationPrice: info.hasReservationPrice,
            hasStockPrice: info.hasStockPrice)
    }

    /// 展示价 = 用户选定口径对应的当前价（与落库口径一致）：
    /// 定金+尾款 / 预约价全款 → 预约价；现货价全款 → 现货价（缺则历史预约价）
    private var batchEntryOptions: (candidates: [ShopCatalogWardrobeEntryOption], incompatible: Bool) {
        let options = items.flatMap { colorChoices(for: $0.id) }.map { entryCandidates(for: $0) }
        let candidates = ShopCatalogWardrobeEntryPolicy.sharedEntryOptions(options)
        return (candidates, candidates.isEmpty && options.contains { !$0.isEmpty })
    }

    private var hasIncompatibleEntryOptions: Bool {
        saveIndividually && batchEntryOptions.incompatible
    }

    private func effectiveSharedEntryOption(in candidates: [ShopCatalogWardrobeEntryOption]) -> ShopCatalogWardrobeEntryOption? {
        guard !candidates.isEmpty else { return nil }
        if let sharedEntryOption, candidates.contains(sharedEntryOption) { return sharedEntryOption }
        for item in items {
            if let preferred = initialEntryOption(for: item.id), candidates.contains(preferred) {
                return preferred
            }
        }
        return candidates.first
    }

    private func price(for archive: CatalogPriceArchive, option: ShopCatalogWardrobeEntryOption?) -> Decimal? {
        switch option {
        case .fullStockPaid, nil:
            return archive.currentStockPrice ?? archive.historicalReservationPrice
        default:
            return archive.currentReservationPrice ?? archive.reservationPurchasePrice
        }
    }

    private func priceLabel(for choice: ShopCatalogWardrobeColorChoice,
                            option: ShopCatalogWardrobeEntryOption?) -> String {
        let archive = store.priceArchive(forProduct: choice.productID, color: choice.color)
        guard let price = price(for: archive, option: option) else { return "价格未填" }
        let amount = ShopCatalogFormat.price(price, currency: archive.usesColorPrice ? archive.currentCurrency : nil)
        switch option {
        case .fullStockPaid, nil: return amount
        default: return "预约 \(amount)"
        }
    }

    private var items: [CatalogProduct] {
        selectedProductIDs.compactMap { id in
            guard !colorChoices(for: id).isEmpty else { return nil }
            return store.product(id: id)
        }
    }

    private var primaryItems: [CatalogProduct] {
        items.filter { ShopCatalogWardrobeCategory.isPrimary($0.category) }
    }

    private var accessoryCandidates: [CatalogProduct] {
        items.filter {
            !ShopCatalogWardrobeCategory.isPrimary($0.category) && $0.id != selection.primaryID
        }
    }

    private var includedItems: [CatalogProduct] {
        if saveIndividually { return items }
        return selection.includedProducts(in: items)
    }

    private var primaryEntryCount: Int {
        primaryItems.reduce(0) { $0 + colorChoices(for: $1.id).count }
    }

    private func colorChoices(for productID: String) -> [ShopCatalogWardrobeColorChoice] {
        (colorChoicesByProduct[productID] ?? []).filter(selectedColors.contains)
    }

    /// 本套实际入手 = 全部主衣物条目 + 勾选小物（§23：主衣物各自成条，都计入）
    private var totalPriceText: String {
        let shared = saveIndividually ? effectiveSharedEntryOption(in: batchEntryOptions.candidates) : nil
        let products = includedItems
        let choices = products.flatMap { colorChoices(for: $0.id) }
        let amounts = choices.compactMap { choice -> CatalogMoney? in
            let archive = store.priceArchive(forProduct: choice.productID, color: choice.color)
            let option = entryOption(for: choice, shared: shared)
            guard let amount = price(for: archive, option: option) else { return nil }
            return CatalogMoney(amount: amount, currency: archive.currentCurrency ?? .unknown)
        }
        return ShopCatalogFormat.priceTotal(amounts, showsCurrency: products.contains { $0.pricesByColor != nil })
    }

    private func entryOption(for choice: ShopCatalogWardrobeColorChoice,
                             shared: ShopCatalogWardrobeEntryOption?) -> ShopCatalogWardrobeEntryOption? {
        if saveIndividually { return shared }
        return effectiveEntryOption(for: choice.productID) ?? initialEntryOption(for: choice)
    }

    var body: some View {
        confirmationContent
        .safeAreaInset(edge: .bottom) {
            if saveIndividually {
                VStack(spacing: 12) {
                    totalSection
                    confirmButton
                }
                .padding(16)
                .background(.ultraThinMaterial)
            }
        }
        .background(
            LiquidBackground(themeSkinWallpaperContext: .timeHall)
                .ignoresSafeArea()
        )
        .interactiveDismissDisabled(isInserting)
        .disabled(isInserting)
        .navigationTitle((saveIndividually ? "加入衣橱" : "加入少女衣橱").appLocalized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }.disabled(isInserting)
            }
        }
        .alert("无法加入衣橱", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .onAppear {
            store.loadFromBundleIfNeeded()
            if !saveIndividually {
                selection.initializePrimary(in: items)
            }
        }
    }

    private var confirmationContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 16) {
                if allowsColorSelection { colorSelectionSection }
                selectedSection
                reservationBatchSection
                if saveIndividually {
                    sharedEntryChoiceSection
                } else {
                    entryChoiceSection
                    primarySection
                    if !accessoryCandidates.isEmpty { accessorySection }
                    if primaryEntryCount > 1 { splitNotice }
                }
                finalPaymentDateSection
                if !saveIndividually { totalSection }
                TextField("备注（选填，写下你想记录的内容）", text: $userNote, axis: .vertical)
                    .padding(14)
                    .themeSkinSectionCard(cornerRadius: 16)
                if !saveIndividually { confirmButton }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
    }

    @Environment(\.colorScheme) private var colorScheme

    private var colorSelectionSection: some View {
        let choices = selectedProductIDs.flatMap { colorChoicesByProduct[$0] ?? [] }
        let allSelected = choices.allSatisfy(selectedColors.contains)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("配色".appLocalized).font(.subheadline.weight(.semibold))
                Spacer()
                Button((allSelected ? "取消全选" : "全选").appLocalized) {
                    selectedColors = allSelected ? [] : Set(choices)
                }
                .buttonStyle(.plain)
                .foregroundStyle(themeManager.accentTextColor)
            }
            ForEach(choices, id: \.self) { choice in
                let isSelected = selectedColors.contains(choice)
                let label = choice.color ?? store.product(id: choice.productID)?.name ?? ""
                let sizes = store.sizeRun(forProduct: choice.productID, color: choice.color)
                HStack {
                    Button {
                        if isSelected { selectedColors.remove(choice) } else { selectedColors.insert(choice) }
                    } label: {
                        Label(label.appLocalized, systemImage: isSelected ? "checkmark.circle.fill" : "circle")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(isSelected ? themeManager.accentTextColor : themeManager.primaryTextColor)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    if isSelected && !sizes.isEmpty {
                        Picker("尺码".appLocalized, selection: Binding(
                            get: { effectiveSize(for: choice) },
                            set: { sizeByColorChoice[choice] = $0 }
                        )) {
                            Text("未选择".appLocalized).tag(nil as String?)
                            ForEach(sizes, id: \.self) { size in Text(size).tag(Optional(size)) }
                        }
                        .pickerStyle(.menu)
                    }
                }
                .frame(minHeight: 34)
            }
        }
        .padding(14)
        .themeSkinSectionCard(cornerRadius: 16)
    }

    private func effectiveSize(for choice: ShopCatalogWardrobeColorChoice) -> String? {
        sizeByColorChoice[choice].flatMap { size in
            store.sizeRun(forProduct: choice.productID, color: choice.color).contains(size) ? size : nil
        }
    }

    private var batchSeries: [CatalogSeries] {
        ShopCatalogPurchaseBatchSelection.requirements(in:
            includedItems.compactMap { store.seriesForPurchase(id: $0.seriesID) })
    }

    @ViewBuilder
    private var reservationBatchSection: some View {
        if !batchSeries.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(batchSeries) { series in
                    if batchSeries.count > 1 { Text(series.name).font(.subheadline) }
                    ShopCatalogPurchaseBatchPicker(series: series, selectedID: Binding(
                        get: { purchaseBatchSelection.selectedIDs[series.id] },
                        set: { purchaseBatchSelection.selectedIDs[series.id] = $0 }))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .themeSkinSectionCard(cornerRadius: 16)
        }
    }

    @ViewBuilder
    private var finalPaymentDateSection: some View {
        if saveIndividually {
            if effectiveSharedEntryOption(in: batchEntryOptions.candidates) == .depositPaid {
                VStack(alignment: .leading, spacing: 10) {
                    Text("尾款时间".appLocalized).font(.subheadline.weight(.semibold))
                    ShopCatalogFinalPaymentDateField(date: $sharedFinalPaymentDate)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .themeSkinSectionCard(cornerRadius: 16)
            }
        } else {
            individualFinalPaymentDateSection
        }
    }

    @ViewBuilder
    private var individualFinalPaymentDateSection: some View {
        let pendingItems = includedItems.filter {
            !selection.includedAccessoryIDs.contains($0.id) && effectiveEntryOption(for: $0.id) == .depositPaid
        }
        if !pendingItems.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("尾款时间".appLocalized).font(.subheadline.weight(.semibold))
                ForEach(pendingItems) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        if pendingItems.count > 1 {
                            Text(item.name).font(.footnote).foregroundStyle(.secondary)
                        }
                        ShopCatalogFinalPaymentDateField(date: Binding(
                            get: { customFinalPaymentDates[item.id] },
                            set: { customFinalPaymentDates[item.id] = $0 }))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .themeSkinSectionCard(cornerRadius: 16)
        }
    }

    // MARK: 已选择的商品

    private var selectedSection: some View {
        let count = items.reduce(0) { $0 + colorChoices(for: $1.id).count }
        let shared = saveIndividually ? effectiveSharedEntryOption(in: batchEntryOptions.candidates) : nil
        return VStack(alignment: .leading, spacing: 10) {
            Text("已选 \(count) 件")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(themeManager.primaryTextColor)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 10) {
                    ForEach(items) { item in
                        ForEach(colorChoices(for: item.id), id: \.self) { choice in
                            selectedItem(item, choice: choice, option: entryOption(for: choice, shared: shared))
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeSkinSectionCard(cornerRadius: 16)
    }

    private func selectedItem(_ product: CatalogProduct, choice: ShopCatalogWardrobeColorChoice,
                              option: ShopCatalogWardrobeEntryOption?) -> some View {
        let size = effectiveSize(for: choice)
        let imageID = ShopCatalogWardrobeImageImporter.references(
            product: product, store: store, selectedColor: choice.color).first
        let asset = imageID.flatMap { store.asset(id: $0) }
        return VStack(alignment: .leading, spacing: 5) {
            ShopCatalogProductThumbnail(reference: asset?.originalURL ?? imageID, mediaKey: asset?.mediaKey,
                                        width: 74, cornerRadius: 9, store: store)
            Text(product.name)
                .font(.system(size: 11))
                .foregroundStyle(themeManager.primaryTextColor)
                .lineLimit(1)
            if let color = choice.color {
                Text([color, size].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundStyle(themeManager.secondaryTextColor)
                    .lineLimit(1)
            }
            Text(priceLabel(for: choice, option: option))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(themeManager.accentTextColor)
        }
        .frame(width: 74)
    }

    // MARK: 加入方式（每件商品按阶段选择；2026-09-27 需求）

    @ViewBuilder
    private var sharedEntryChoiceSection: some View {
        let options = batchEntryOptions
        if !options.candidates.isEmpty || options.incompatible {
            VStack(alignment: .leading, spacing: 12) {
                Text("加入方式".appLocalized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(themeManager.primaryTextColor)
                if options.incompatible {
                    Text("所选商品没有共同的加入方式，请返回分开选择。")
                        .font(.footnote)
                        .foregroundStyle(themeManager.secondaryTextColor)
                } else if let first = items.first {
                    let phase = entryPhaseAndPrices(for: first.id).phase
                    let selected = effectiveSharedEntryOption(in: options.candidates)
                    ForEach(options.candidates, id: \.self) { option in
                        entryChoiceRow(option: option, phase: phase, isSelected: selected == option) {
                            sharedEntryOption = option
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .themeSkinSectionCard(cornerRadius: 16)
            .accessibilityIdentifier("catalog.wardrobe.sharedEntryOptions")
        }
    }

    /// 「加入方式」选择段：候选与文案按阶段策略取（与详情页弹窗同一份
    /// `ShopCatalogWardrobeEntryPolicy`），用户选定后金额预览与落库口径联动。
    /// 候选为空（无可用价格档案）的商品不出现在这里，落库时走现货兜底。
    private var entryChoiceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("加入方式".appLocalized)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(themeManager.primaryTextColor)
            Text("（按每件商品当前的销售阶段选择记账方式，金额仍由系统自动读取）".appLocalized)
                .font(.system(size: 11))
                .foregroundStyle(themeManager.tertiaryTextColor)
            ForEach(includedItems) { item in
                let candidates = entryCandidates(for: item.id)
                if !candidates.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.name)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(themeManager.secondaryTextColor)
                            .lineLimit(1)
                        ForEach(candidates, id: \.self) { candidate in
                            entryChoiceRow(
                                option: candidate,
                                phase: entryPhaseAndPrices(for: item.id).phase,
                                isSelected: effectiveEntryOption(for: item.id) == candidate
                            ) { entryOptionByProduct[item.id] = candidate }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeSkinSectionCard(cornerRadius: 16)
    }

    /// 单个加入方式选项行（radio 风格，与详情页弹窗的选择段同款）
    private func entryChoiceRow(option: ShopCatalogWardrobeEntryOption, phase: ShopCatalogPurchasePhase,
                                isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 17))
                    .foregroundStyle(isSelected ? themeManager.accentTextColor : themeManager.tertiaryTextColor)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ShopCatalogWardrobeEntryPolicy.choiceTitle(for: option, phase: phase).appLocalized)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(themeManager.primaryTextColor)
                    Text(ShopCatalogWardrobeEntryPolicy.choiceCaption(for: option).appLocalized)
                        .font(.system(size: 11))
                        .foregroundStyle(themeManager.tertiaryTextColor)
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: 主衣物（radio，§20）

    private var primarySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("请选择主衣物".appLocalized)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(themeManager.primaryTextColor)
            Text("（主衣物决定衣橱记录的类型）".appLocalized)
                .font(.system(size: 11))
                .foregroundStyle(themeManager.tertiaryTextColor)

            let candidates = primaryItems.isEmpty ? items : primaryItems
            ForEach(candidates) { item in
                Button {
                    selection.primaryID = item.id
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: selection.primaryID == item.id ? "largecircle.fill.circle" : "circle")
                            .font(.system(size: 17))
                            .foregroundStyle(selection.primaryID == item.id ? themeManager.accentTextColor : themeManager.tertiaryTextColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(themeManager.primaryTextColor)
                            Text("\(item.category) · 决定主类型".appLocalized)
                                .font(.system(size: 11))
                                .foregroundStyle(themeManager.tertiaryTextColor)
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeSkinSectionCard(cornerRadius: 16)
    }

    // MARK: 小物（checkbox，§21）

    private var accessorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("小物".appLocalized)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(themeManager.primaryTextColor)
            Text("（勾选后写入小物栏，随主衣物一起入库）".appLocalized)
                .font(.system(size: 11))
                .foregroundStyle(themeManager.tertiaryTextColor)
            ForEach(accessoryCandidates) { item in
                Button {
                    if selection.accessoryIDs.contains(item.id) {
                        selection.accessoryIDs.remove(item.id)
                    } else {
                        selection.accessoryIDs.insert(item.id)
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: selection.accessoryIDs.contains(item.id) ? "checkmark.square.fill" : "square")
                            .font(.system(size: 16))
                            .foregroundStyle(selection.accessoryIDs.contains(item.id) ? themeManager.accentTextColor : themeManager.tertiaryTextColor)
                        Text(item.name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(themeManager.primaryTextColor)
                        Spacer()
                        if let choice = colorChoices(for: item.id).first {
                            Text(priceLabel(for: choice, option: entryOption(for: choice, shared: nil)))
                                .font(.system(size: 12))
                                .foregroundStyle(themeManager.secondaryTextColor)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeSkinSectionCard(cornerRadius: 16)
    }

    // MARK: 多主衣物拆分提示（§23）

    private var splitNotice: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 13))
            Text("检测到 \(primaryEntryCount) 件主衣物，将拆成 \(primaryEntryCount) 条衣橱条目（小物随第一条记录入库）".appLocalized)
                .font(.system(size: 12))
        }
        .foregroundStyle(themeManager.accentTextColor)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(themeManager.accentTextColor.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: 总价 + 确认

    private var totalSection: some View {
        HStack {
            Text((saveIndividually ? "所选商品合计" : "本套实际入手").appLocalized)
                .font(.system(size: 14))
                .foregroundStyle(themeManager.secondaryTextColor)
            Spacer()
            Text(totalPriceText)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(themeManager.accentTextColor)
        }
        .padding(.horizontal, 4)
    }

    private var confirmButton: some View {
        Button {
            confirmInsert()
        } label: {
            Group {
                if isInserting {
                    ProgressView().tint(.white).padding(.vertical, 14)
                } else {
                    Text("确认加入衣橱".appLocalized)
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.vertical, 14)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(ThemeSkinPrimaryButtonStyle(fallbackTint: .pink, cornerRadius: 16, verticalPadding: 14))
        .disabled(!canConfirm)
        .accessibilityIdentifier("catalog.wardrobe.confirm")
    }

    // MARK: 入库

    private var canConfirm: Bool {
        !isInserting && !includedItems.isEmpty && !needsPurchaseBatchSelection && !hasIncompatibleEntryOptions
    }

    private func confirmInsert() {
        guard canConfirm else { return }
        isInserting = true
        Task { @MainActor in
            defer { isInserting = false }
            await performInsert()
        }
    }

    private func performInsert() async {
        guard selection.primaryID != nil || !items.isEmpty else {
            errorText = "请先选择主衣物"
            return
        }
        let keptAccessoryIDs: Set<String> = saveIndividually ? [] : selection.includedAccessoryIDs
        if needsPurchaseBatchSelection {
            errorText = "请选择购买的团次或批次"
            return
        }
        // 价格口径（2026-09-27 需求）：按用户在「加入方式」段选定的口径落库，
        // 映射唯一口径 `ShopCatalogWardrobeEntryPolicy.priceMode`（与详情页弹窗共用）；
        // 预约价口径须有可用预约记录（makeDraft 会 guard），缺记录回退现货兜底；
        // 候选为空（无任何价格档案）的商品维持既有现货兜底。
        let shared = saveIndividually ? effectiveSharedEntryOption(in: batchEntryOptions.candidates) : nil
        let selections = includedItems.flatMap { item -> [ShopCatalogWardrobeDraftBuilder.Selection] in
            let id = item.id
            return colorChoices(for: id).map { choice in
                let archive = store.priceArchive(forProduct: id, color: choice.color)
                let resolvedMode: ShopCatalogWardrobeDraftBuilder.PriceMode
                switch entryOption(for: choice, shared: shared) {
                case .fullStockPaid:
                    resolvedMode = .fullStock
                case let option? where archive.reservationPurchasePrice != nil:
                    let deposit = ShopCatalogWardrobeEntryPolicy.backendDeposit(
                        currentDeposit: archive.currentDeposit,
                        reservationPrice: archive.currentReservationPrice ?? 0)
                    resolvedMode = ShopCatalogWardrobeEntryPolicy.priceMode(for: option, backendDeposit: deposit)
                default:
                    resolvedMode = .stock
                }
                return ShopCatalogWardrobeDraftBuilder.Selection(
                    productID: id,
                    color: choice.color,
                    size: effectiveSize(for: choice),
                    priceMode: resolvedMode,
                    reservationBatchID: reservationBatchBySeries[item.seriesID],
                    customFinalPaymentDate: saveIndividually ? sharedFinalPaymentDate : customFinalPaymentDates[id]
                )
            }
        }
        do {
            let pairs = try saveIndividually
                ? ShopCatalogWardrobeIndividualAddition(
                    productIDs: selectedProductIDs.filter { !colorChoices(for: $0).isEmpty })
                    .makeDrafts(selections: selections, store: store)
                : ShopCatalogWardrobeDraftBuilder.makeSplitDrafts(
                    selections: selections, accessoryProductIDs: keptAccessoryIDs,
                    store: store, primaryProductID: selection.primaryID)
            _ = try await ShopCatalogWardrobeAddition.addSet(
                drafts: pairs.map { (draft: $0.draft.with(note: userNote), selection: $0.selection) },
                accessoryProductIDs: keptAccessoryIDs,
                accessorySelections: Dictionary(selections.filter { keptAccessoryIDs.contains($0.productID) }
                    .map { ($0.productID, $0) }, uniquingKeysWith: { first, _ in first }),
                store: store,
                modelContext: modelContext
            )
            onFinished(pairs.count)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
