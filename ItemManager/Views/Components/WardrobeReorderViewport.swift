import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class WardrobeReorderSession<ID: Hashable> {
    private var source: ID?
    private var token: String?

    var isDragging: Bool { source != nil }

    func begin(_ id: ID) -> NSItemProvider {
        let token = UUID().uuidString
        source = id
        self.token = token
        let provider = NSItemProvider()
        provider.registerDataRepresentation(for: .plainText, visibility: .ownProcess) { completion in
            completion(Data(token.utf8), nil)
            return nil
        }
        return provider
    }

    func receiveDrop(from providers: [NSItemProvider], completion: @escaping @MainActor (ID?) -> Void) -> Bool {
        let type = UTType.plainText.identifier
        guard let token, let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type) }) else { return false }
        // 系统转交拖放对象时可能重建 NSItemProvider，来源以注册的数据为准。
        provider.loadDataRepresentation(forTypeIdentifier: type) { [weak self] data, _ in
            let received = data.flatMap { String(data: $0, encoding: .utf8) }
            Task { @MainActor in
                guard let self, self.token == token, received == token else {
                    completion(nil)
                    return
                }
                let source = self.source
                self.cancel()
                completion(source)
            }
        }
        return true
    }

    func cancel() {
        source = nil
        token = nil
    }
}

private struct WardrobeReorderTarget<ID: Hashable>: ViewModifier {
    let id: ID
    @Environment(\.wardrobeReorderSpace) private var space

    func body(content: Content) -> some View {
        content.background {
            if let space {
                GeometryReader { geometry in
                    Color.clear.preference(key: WardrobeReorderCardFrames<ID>.self,
                                           value: [id: geometry.frame(in: .named(space))])
                }
            }
        }
    }
}

extension View {
    func wardrobeReorderTarget<ID: Hashable>(_ id: ID) -> some View {
        modifier(WardrobeReorderTarget(id: id))
    }
}

private extension EnvironmentValues {
    @Entry var wardrobeReorderSpace: Namespace.ID? = nil
}

private struct WardrobeReorderCardFrames<ID: Hashable>: PreferenceKey {
    static var defaultValue: [ID: CGRect] { [:] }

    static func reduce(value: inout [ID: CGRect], nextValue: () -> [ID: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

struct WardrobeReorderViewport<ID: Hashable, Content: View>: View {
    let ids: [ID]
    let session: WardrobeReorderSession<ID>?
    let columns: Int
    var topInset: CGFloat = 0
    var topAnchor: AnyHashable? = nil
    var highlightColor: Color? = nil
    let scrollID: (Int, ID) -> AnyHashable
    let move: (ID, ID) -> Void
    @ViewBuilder let content: () -> Content
    @Namespace private var space
    @Environment(\.wardrobeStoragePalette) private var palette
    @State private var drop = WardrobeReorderDropState<ID>()

    var body: some View {
        GeometryReader { geometry in
            let inset = min(topInset, geometry.size.height)
            let bounds = CGRect(x: 0, y: inset, width: geometry.size.width, height: geometry.size.height - inset)
            ScrollViewReader { proxy in
                content()
                    .coordinateSpace(name: space)
                    .environment(\.wardrobeReorderSpace, session == nil ? nil : space)
                    .contentShape(Rectangle())
                    .onPreferenceChange(WardrobeReorderCardFrames<ID>.self) { drop.updateFrames($0, in: bounds) }
                    .onDrop(of: session == nil ? [] : [.plainText], delegate: WardrobeReorderDrop(
                        ids: ids, session: session, columns: columns, state: drop, bounds: bounds,
                        scroll: { index, id, anchor in
                            let target = index == 0 && anchor == .top ? topAnchor ?? scrollID(index, id) : scrollID(index, id)
                            proxy.scrollTo(target, anchor: anchor)
                        }, move: move))
                    .overlay(alignment: .topLeading) {
                        if let frame = drop.highlight {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(highlightColor ?? palette.accent.color, lineWidth: 2)
                                .frame(width: frame.width, height: frame.height)
                                .position(x: frame.midX, y: frame.midY)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
            }
        }
        .clipped()
        .onChange(of: session == nil) { drop.reset() }
        .onChange(of: ids) { session?.cancel(); drop.reset() }
        .onDisappear { drop.reset() }
    }
}

@MainActor
@Observable
private final class WardrobeReorderDropState<ID: Hashable> {
    private enum Edge { case top, bottom }
    private(set) var highlight: CGRect?
    @ObservationIgnored private var frames: [ID: CGRect] = [:]
    @ObservationIgnored private var location: CGPoint?
    @ObservationIgnored private var edge: Edge?
    @ObservationIgnored private var scrollTask: Task<Void, Never>?

    func updateFrames(_ frames: [ID: CGRect], in bounds: CGRect) {
        self.frames = frames
        if let location { highlight = target(at: location, in: bounds)?.value.intersection(bounds) }
    }

    func target(at point: CGPoint, in bounds: CGRect) -> (key: ID, value: CGRect)? {
        frames.lazy.filter { $0.value.intersects(bounds) }.min {
            distanceSquared(from: point, to: $0.value) < distanceSquared(from: point, to: $1.value)
        }
    }

    private func distanceSquared(from point: CGPoint, to frame: CGRect) -> CGFloat {
        let dx = point.x - min(max(point.x, frame.minX), frame.maxX)
        let dy = point.y - min(max(point.y, frame.minY), frame.maxY)
        return dx * dx + dy * dy
    }

    func update(at point: CGPoint, in bounds: CGRect, ids: [ID], columns: Int, session: WardrobeReorderSession<ID>,
                scroll: @escaping (Int, ID, UnitPoint) -> Void) {
        guard bounds.contains(point) else { reset(); return }
        location = point
        highlight = target(at: point, in: bounds)?.value.intersection(bounds)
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
                guard !Task.isCancelled, let self, session.isDragging else { return }
                let isVisible: (ID) -> Bool = { self.frames[$0]?.intersects(bounds) == true }
                let visibleIndex = newEdge == .top ? ids.firstIndex(where: isVisible) : ids.lastIndex(where: isVisible)
                guard let visibleIndex else { continue }
                let index = min(max(visibleIndex + (newEdge == .top ? -columns : columns), 0), ids.count - 1)
                guard index != previousIndex else { continue }
                previousIndex = index
                scroll(index, ids[index], newEdge == .top ? .top : .bottom)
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

private struct WardrobeReorderDrop<ID: Hashable>: DropDelegate {
    let ids: [ID]
    let session: WardrobeReorderSession<ID>?
    let columns: Int
    let state: WardrobeReorderDropState<ID>
    let bounds: CGRect
    let scroll: (Int, ID, UnitPoint) -> Void
    let move: (ID, ID) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        session?.isDragging == true && info.hasItemsConforming(to: [.plainText])
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let session else { return DropProposal(operation: .cancel) }
        state.update(at: info.location, in: bounds, ids: ids, columns: columns, session: session, scroll: scroll)
        return DropProposal(operation: bounds.contains(info.location) ? .move : .cancel)
    }

    func dropExited(info: DropInfo) { state.reset() }

    func performDrop(info: DropInfo) -> Bool {
        defer { state.reset() }
        guard let session,
              bounds.contains(info.location),
              let target = state.target(at: info.location, in: bounds)?.key else { return false }
        return session.receiveDrop(from: info.itemProviders(for: [.plainText])) { source in
            if let source { move(source, target) }
        }
    }
}
