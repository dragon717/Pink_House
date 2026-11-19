#if os(iOS)
import SwiftData
import SwiftUI
import UIKit

struct WatchDialGarmentSettings: View {
    @State private var showingEditor = false

    var body: some View {
        AdaptiveSection(header: "Apple Watch 表盘") {
            Button {
                showingEditor = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "applewatch")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("设计我的表盘").font(.subheadline.weight(.semibold))
                        Text("颜色、裙装和配件的位置")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
            .adaptiveRow(showDivider: false)
        }
        .sheet(isPresented: $showingEditor) { WatchDialEditor() }
    }
}

struct WatchDialEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var layout: WatchDialLayout
    @State private var images: [WatchDialSlot: CGImage] = [:]
    @State private var selectedSlot: WatchDialSlot?
    @State private var pickerSlot: WatchDialSlot?
    @State private var showMoveControls = false
    @ScaledMetric(relativeTo: .body) private var slotMinimumWidth = 140.0
    private let saveLayout: (WatchDialLayout) -> Void

    init() {
        _layout = State(initialValue: PhoneWatchWardrobeSync.shared.dialLayout)
        saveLayout = { PhoneWatchWardrobeSync.shared.setDialLayout($0) }
    }

    #if DEBUG
    init(previewLayout: WatchDialLayout) {
        _layout = State(initialValue: previewLayout)
        saveLayout = { _ in }
    }
    #endif

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    WatchDialLayoutPreview(
                        palette: layout.palette, placements: layout.placements, images: images,
                        selectedSlot: selectedSlot, select: { selectedSlot = $0 }, move: move
                    )
                    .padding(.top, 8)

                    if selectedSlot != nil, showMoveControls {
                        moveControls
                    } else {
                        Text("拖动表盘上的裙装和配件，摆到喜欢的位置")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    palettePicker
                    itemPicker
                }
                .frame(maxWidth: 480)
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Apple Watch 表盘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(item: $pickerSlot) { slot in
                WatchDialProductPicker(slot: slot) { data in
                    place(data, at: slot)
                }
            }
        }
        .onAppear {
            images = layout.placements.reduce(into: [:]) { result, placement in
                result[placement.id] = UIImage(data: placement.imageData)?.cgImage
            }
        }
    }

    private var palettePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("表盘颜色").font(.headline)
            ViewThatFits(in: .horizontal) {
                paletteSwatches
                ScrollView(.horizontal) { paletteSwatches }
                    .scrollIndicators(.hidden)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var paletteSwatches: some View {
        HStack(spacing: 8) {
            ForEach(DialPalette.allCases, id: \.self) { palette in
                Button {
                    layout.palette = palette
                    save()
                } label: {
                    VStack(spacing: 5) {
                        Circle()
                            .fill(LinearGradient(colors: [palette.highlight, palette.edge],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 34, height: 34)
                            .overlay {
                                if layout.palette == palette {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(palette.metal)
                                }
                            }
                            .padding(4)
                            .background {
                                Circle().strokeBorder(layout.palette == palette ? Color.accentColor : .clear,
                                                      lineWidth: 1.5)
                            }
                        Text(palette.title)
                            .font(.caption2)
                            .foregroundStyle(.primary)
                            .fixedSize()
                    }
                    .frame(minWidth: 52, maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(layout.palette == palette ? .isSelected : [])
            }
        }
    }

    private var itemPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("表盘摆件").font(.headline)
                Spacer(minLength: 8)
                Text("最多 1 条裙装 · 3 件配件")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: slotMinimumWidth), spacing: 8)], spacing: 8) {
                ForEach(WatchDialSlot.allCases) { slot in
                    itemTile(for: slot)
                }
            }
        }
    }

    private func itemTile(for slot: WatchDialSlot) -> some View {
        let placed = layout.placements.contains { $0.id == slot }
        return Group {
            if placed {
                Menu {
                    Button("调整位置", systemImage: "arrow.up.and.down.and.arrow.left.and.right") {
                        selectedSlot = slot
                        showMoveControls = true
                    }
                    Button("更换商品", systemImage: "photo.on.rectangle") { pickerSlot = slot }
                    Button("移除", systemImage: "trash", role: .destructive) { remove(slot) }
                } label: { itemLabel(for: slot, placed: true) }
            } else {
                Button { pickerSlot = slot } label: { itemLabel(for: slot, placed: false) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(slot.editorTitle))
        .accessibilityValue(placed ? Text("已添加") : Text("未添加"))
    }

    private func itemLabel(for slot: WatchDialSlot, placed: Bool) -> some View {
        HStack(spacing: 8) {
            Group {
                if let image = images[slot] {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .padding(3)
                } else {
                    Image(systemName: slot.editorSymbol)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .frame(width: 32, height: 32)
            .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)
            Text(slot.editorTitle)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
            Image(systemName: placed ? "ellipsis" : "plus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(9)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(selectedSlot == slot ? Color.accentColor.opacity(0.7) : .clear, lineWidth: 1)
        }
    }

    private var moveControls: some View {
        HStack(spacing: 3) {
            moveButton("左移", symbol: "arrow.left", dx: -0.04, dy: 0)
            moveButton("上移", symbol: "arrow.up", dx: 0, dy: -0.04)
            moveButton("下移", symbol: "arrow.down", dx: 0, dy: 0.04)
            moveButton("右移", symbol: "arrow.right", dx: 0.04, dy: 0)
            Button("结束调整") { showMoveControls = false }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 6)
        }
    }

    private func moveButton(_ title: LocalizedStringKey, symbol: String, dx: Double, dy: Double) -> some View {
        Button {
            guard let selectedSlot, let item = layout.placements.first(where: { $0.id == selectedSlot }) else { return }
            move(selectedSlot, to: CGPoint(x: item.x + dx, y: item.y + dy))
        } label: {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .frame(width: 42, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }

    private func place(_ data: Data, at slot: WatchDialSlot) {
        guard let image = UIImage(data: data)?.cgImage else { return }
        let previous = layout.placements.first { $0.id == slot }
        let item = WatchDialPlacement(id: slot, x: previous?.x ?? slot.defaultX,
                                      y: previous?.y ?? slot.defaultY, imageData: data)
        layout.placements.removeAll { $0.id == slot }
        layout.placements.append(item)
        images[slot] = image
        selectedSlot = slot
        save()
    }

    private func move(_ slot: WatchDialSlot, to point: CGPoint) {
        guard let index = layout.placements.firstIndex(where: { $0.id == slot }) else { return }
        let location = slot.clamped(point)
        layout.placements[index].x = location.x
        layout.placements[index].y = location.y
        selectedSlot = slot
        save()
    }

    private func remove(_ slot: WatchDialSlot) {
        layout.placements.removeAll { $0.id == slot }
        images.removeValue(forKey: slot)
        if selectedSlot == slot {
            selectedSlot = nil
            showMoveControls = false
        }
        save()
    }

    private func save() {
        saveLayout(layout)
    }
}

private struct WatchDialLayoutPreview: View {
    let palette: DialPalette
    let placements: [WatchDialPlacement]
    let images: [WatchDialSlot: CGImage]
    let selectedSlot: WatchDialSlot?
    let select: (WatchDialSlot) -> Void
    let move: (WatchDialSlot, CGPoint) -> Void

    @GestureState private var drag: DialDrag?

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                DialView(palette: palette, pieces: placements.compactMap { item in
                    images[item.id].map { WatchDialPiece(placement: displayed(item, in: size), image: $0) }
                })
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                ForEach(placements) { item in
                    let shown = displayed(item, in: size)
                    let focused = drag.map { $0.slot == item.id } ?? (item.id == selectedSlot)
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(focused ? palette.metal.opacity(0.9) : .clear,
                                      style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .frame(width: size.width * item.id.widthFraction, height: size.height * item.id.heightFraction)
                        .contentShape(Rectangle())
                        .position(x: size.width * shown.x, y: size.height * shown.y)
                        .gesture(dragGesture(for: item, in: size))
                        .onTapGesture { select(item.id) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(item.id.editorTitle))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { select(item.id) }
                        .accessibilityAction(named: Text("左移")) { nudge(item, by: CGSize(width: -0.04, height: 0)) }
                        .accessibilityAction(named: Text("右移")) { nudge(item, by: CGSize(width: 0.04, height: 0)) }
                        .accessibilityAction(named: Text("上移")) { nudge(item, by: CGSize(width: 0, height: -0.04)) }
                        .accessibilityAction(named: Text("下移")) { nudge(item, by: CGSize(width: 0, height: 0.04)) }
                        .zIndex(focused ? 1 : 0)
                }
            }
            .coordinateSpace(name: DialDragSpace.preview)
        }
        .aspectRatio(410.0 / 502.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .overlay { RoundedRectangle(cornerRadius: 32).strokeBorder(.black, lineWidth: 2).allowsHitTesting(false) }
        .padding(4)
        .background {
            RoundedRectangle(cornerRadius: 35)
                .fill(LinearGradient(colors: [Color(white: 0.81), Color(white: 0.36), Color(white: 0.70)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .shadow(color: .black.opacity(0.19), radius: 9, x: 0, y: 5)
        .frame(maxWidth: 208)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(Text("表盘预览"))
    }

    private func displayed(_ item: WatchDialPlacement, in size: CGSize) -> WatchDialPlacement {
        guard let drag, drag.slot == item.id else { return item }
        let point = location(of: item, movedBy: drag.translation, in: size)
        var displayed = item
        displayed.x = point.x
        displayed.y = point.y
        return displayed
    }

    private func dragGesture(for item: WatchDialPlacement, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named(DialDragSpace.preview))
            .updating($drag) { value, state, _ in
                state = DialDrag(slot: item.id, translation: value.translation)
            }
            .onEnded { value in move(item.id, location(of: item, movedBy: value.translation, in: size)) }
    }

    private func location(of item: WatchDialPlacement, movedBy translation: CGSize, in size: CGSize) -> CGPoint {
        item.id.clamped(CGPoint(x: item.x + translation.width / max(size.width, 1),
                                y: item.y + translation.height / max(size.height, 1)))
    }

    private func nudge(_ item: WatchDialPlacement, by distance: CGSize) {
        move(item.id, CGPoint(x: item.x + distance.width, y: item.y + distance.height))
    }

    private enum DialDragSpace: Hashable { case preview }

    private struct DialDrag {
        let slot: WatchDialSlot
        let translation: CGSize
    }
}

private extension WatchDialSlot {
    var editorTitle: LocalizedStringKey {
        switch self {
        case .garment: "裙装"
        case .accessoryOne: "配件 1"
        case .accessoryTwo: "配件 2"
        case .accessoryThree: "配件 3"
        }
    }

    var editorSymbol: String { self == .garment ? "tshirt" : "sparkles" }

    func clamped(_ point: CGPoint) -> CGPoint {
        CGPoint(x: clampedX(point.x), y: clampedY(point.y))
    }
}

#endif
