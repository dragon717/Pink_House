import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class WardrobeStorageInlineItemOrder {
    private(set) var entries: [WardrobeStorageEntry]
    @ObservationIgnored private var draggingID: String?
    @ObservationIgnored private var dragToken: String?

    var isDragging: Bool { draggingID != nil }

    init(entries: [WardrobeStorageEntry]) {
        self.entries = entries
    }

    func beginDrag(_ id: String) -> NSItemProvider {
        draggingID = id
        let provider = NSItemProvider()
        let token = UUID().uuidString
        dragToken = token
        provider.suggestedName = token
        provider.registerDataRepresentation(for: .plainText, visibility: .ownProcess) { completion in
            completion(Data(id.utf8), nil)
            return nil
        }
        return provider
    }

    func finishDrag(at targetID: String?, providers: [NSItemProvider]) -> Bool {
        guard let draggingID, let dragToken, providers.contains(where: { $0.suggestedName == dragToken }) else { return false }
        self.draggingID = nil
        self.dragToken = nil
        guard let source = entries.firstIndex(where: { $0.id == draggingID }),
              let target = entries.firstIndex(where: { $0.id == targetID }) else { return false }
        move(from: source, to: target)
        return true
    }

    func move(_ id: String, by offset: Int) {
        guard let source = entries.firstIndex(where: { $0.id == id }),
              entries.indices.contains(source + offset) else { return }
        move(from: source, to: source + offset)
    }

    private func move(from source: Int, to target: Int) {
        guard source != target else { return }
        let entry = entries.remove(at: source)
        entries.insert(entry, at: target)
    }
}

struct WardrobeStorageItemReordering: ViewModifier {
    let id: String
    let order: WardrobeStorageInlineItemOrder?
    @Environment(\.wardrobeStoragePalette) private var palette
    @Environment(\.wardrobeStorageReorderSpace) private var space

    func body(content: Content) -> some View {
        if let order {
            content
                .overlay(alignment: .topLeading) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.primary.color)
                        .padding(6)
                        .background(palette.label.color, in: Circle())
                        .padding(4)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .background {
                    if let space {
                        GeometryReader { geometry in
                            Color.clear.preference(key: WardrobeStorageCardFrames.self,
                                                   value: [id: geometry.frame(in: .named(space))])
                        }
                    }
                }
                .onDrag { order.beginDrag(id) }
                .accessibilityAction(named: Text("上移".appLocalized)) { order.move(id, by: -1) }
                .accessibilityAction(named: Text("下移".appLocalized)) { order.move(id, by: 1) }
        } else {
            content
        }
    }
}

private extension EnvironmentValues {
    @Entry var wardrobeStorageReorderSpace: Namespace.ID? = nil
}

private struct WardrobeStorageCardFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

struct WardrobeStorageReorderViewport<Content: View>: View {
    let order: WardrobeStorageInlineItemOrder?
    let scrollID: (Int, WardrobeStorageEntry) -> AnyHashable
    @ViewBuilder let content: () -> Content
    @Namespace private var space
    @Environment(\.wardrobeStoragePalette) private var palette
    @State private var drop = WardrobeStorageDropState()

    var body: some View {
        GeometryReader { geometry in
            let bounds = CGRect(origin: .zero, size: geometry.size)
            ScrollViewReader { proxy in
                content()
                    .coordinateSpace(name: space)
                    .environment(\.wardrobeStorageReorderSpace, order == nil ? nil : space)
                    .contentShape(Rectangle())
                    .onPreferenceChange(WardrobeStorageCardFrames.self) { drop.updateFrames($0, in: bounds) }
                    .onDrop(of: order == nil ? [] : [.plainText],
                            delegate: WardrobeStorageItemDrop(order: order, state: drop, bounds: bounds) { index, entry, anchor in
                        proxy.scrollTo(scrollID(index, entry), anchor: anchor)
                    })
                    .overlay(alignment: .topLeading) {
                        if let frame = drop.highlight {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(palette.accent.color, lineWidth: 2)
                                .frame(width: frame.width, height: frame.height)
                                .position(x: frame.midX, y: frame.midY)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
            }
        }
        .clipped()
        .onChange(of: order == nil) { drop.reset() }
        .onDisappear { drop.reset() }
    }
}

@MainActor
@Observable
private final class WardrobeStorageDropState {
    private enum Edge { case top, bottom }
    private(set) var highlight: CGRect?
    @ObservationIgnored private var frames: [String: CGRect] = [:]
    @ObservationIgnored private var location: CGPoint?
    @ObservationIgnored private var edge: Edge?
    @ObservationIgnored private var scrollTask: Task<Void, Never>?

    func updateFrames(_ frames: [String: CGRect], in bounds: CGRect) {
        self.frames = frames
        if let location { highlight = target(at: location, in: bounds)?.value }
    }

    func target(at point: CGPoint, in bounds: CGRect) -> (key: String, value: CGRect)? {
        frames.lazy.filter { $0.value.intersects(bounds) }.min {
            distanceSquared(from: point, to: $0.value) < distanceSquared(from: point, to: $1.value)
        }
    }

    private func distanceSquared(from point: CGPoint, to frame: CGRect) -> CGFloat {
        let dx = point.x - min(max(point.x, frame.minX), frame.maxX)
        let dy = point.y - min(max(point.y, frame.minY), frame.maxY)
        return dx * dx + dy * dy
    }

    func update(at point: CGPoint, in bounds: CGRect, order: WardrobeStorageInlineItemOrder,
                scroll: @escaping (Int, WardrobeStorageEntry, UnitPoint) -> Void) {
        location = point
        highlight = target(at: point, in: bounds)?.value
        let inset = min(40, bounds.height / 5)
        let newEdge: Edge? = point.y < bounds.minY + inset ? .top : point.y > bounds.maxY - inset ? .bottom : nil
        guard edge != newEdge else { return }
        scrollTask?.cancel()
        edge = newEdge
        guard let newEdge else { return }
        scrollTask = Task { [weak self] in
            var previousIndex: Int?
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled, let self, order.isDragging else { return }
                let entries = order.entries
                let isVisible: (WardrobeStorageEntry) -> Bool = { self.frames[$0.id]?.intersects(bounds) == true }
                let visibleIndex = newEdge == .top ? entries.firstIndex(where: isVisible) : entries.lastIndex(where: isVisible)
                guard let visibleIndex else { continue }
                let index = min(max(visibleIndex + (newEdge == .top ? -2 : 2), 0), entries.count - 1)
                guard index != visibleIndex, index != previousIndex else { continue }
                previousIndex = index
                scroll(index, entries[index], newEdge == .top ? .top : .bottom)
            }
        }
    }

    func reset() {
        location = nil
        highlight = nil
        edge = nil
        scrollTask?.cancel()
        scrollTask = nil
    }
}

private struct WardrobeStorageItemDrop: DropDelegate {
    let order: WardrobeStorageInlineItemOrder?
    let state: WardrobeStorageDropState
    let bounds: CGRect
    let scroll: (Int, WardrobeStorageEntry, UnitPoint) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        order?.isDragging == true && info.hasItemsConforming(to: [.plainText])
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let order else { return DropProposal(operation: .cancel) }
        state.update(at: info.location, in: bounds, order: order, scroll: scroll)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) { state.reset() }

    func performDrop(info: DropInfo) -> Bool {
        defer { state.reset() }
        let target = state.target(at: info.location, in: bounds)?.key
        return order?.finishDrag(at: target, providers: info.itemProviders(for: [.plainText])) == true
    }
}
