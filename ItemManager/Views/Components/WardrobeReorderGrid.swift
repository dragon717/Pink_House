import SwiftUI
import OSLog

struct WardrobeGridDragActions {
    let move: (UUID, CGPoint) -> Void
    let finish: (UUID, CGPoint) -> Void
    let cancel: (UUID) -> Void
}

private struct WardrobeGridDragGesture: ViewModifier {
    let id: UUID
    let actions: WardrobeGridDragActions
    @GestureState private var dragging = false

    func body(content: Content) -> some View {
        content
            .opacity(dragging ? 0.7 : 1)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.35)
                    .sequenced(before: DragGesture(minimumDistance: 1, coordinateSpace: .named("wardrobeViewport")))
                    .updating($dragging) { state, dragging, _ in
                        if case .second(true, .some) = state { dragging = true }
                    }
                    .onChanged { state in
                        if case let .second(true, location?) = state { actions.move(id, location.location) }
                    }
                    .onEnded { state in
                        if case let .second(true, location?) = state { actions.finish(id, location.location) }
                    }
            )
            .onChange(of: dragging) { wasDragging, isDragging in
                if wasDragging && !isDragging { Task { @MainActor in actions.cancel(id) } }
            }
    }
}

extension View {
    func wardrobeReorderGesture(for id: UUID, actions: WardrobeGridDragActions) -> some View {
        modifier(WardrobeGridDragGesture(id: id, actions: actions))
    }
}

private final class WardrobeGridViewport {
    var frames: [UUID: CGRect] = [:]
    var bounds = CGRect.zero
    var source: UUID?
    var order: WardrobeDragOrder<UUID>?
    var scrollingUp: Bool?
    var location: CGPoint?
}

/// 适用衣橱内的排序。直接用当前触点和可见卡片的位置决定落点。
struct WardrobeReorderGrid<Content: View>: View {
    let original: WardrobeDragOrder<UUID>
    let selection: Set<UUID>
    let edgeScrolling: Bool
    let commit: (WardrobeDragOrder<UUID>) -> Void
    @ViewBuilder let content: (WardrobeDragOrder<UUID>, WardrobeGridDragActions) -> Content

    @State private var drag: WardrobeDragOrder<UUID>?
    @State private var viewport = WardrobeGridViewport()
    @State private var scrollTask: Task<Void, Never>?

    var body: some View {
        ScrollViewReader { proxy in
            content(drag ?? original, WardrobeGridDragActions(
                move: { move($0, to: $1, proxy: proxy) },
                finish: { finish($0, at: $1) },
                cancel: { if viewport.source == $0 { cancel() } }
            ))
            .onPreferenceChange(WardrobeVisibleItemFramePreferenceKey.self) { viewport.frames = $0 }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("wardrobeViewport")) } action: { viewport.bounds = $0 }
        }
        .onChange(of: original.ids) { cancel() }
        .onChange(of: selection) { cancel() }
        .onDisappear { cancel() }
    }

    private func move(_ id: UUID, to location: CGPoint, proxy: ScrollViewProxy) {
        if viewport.source != id {
            var order = original
            order.begin(id, selection: selection)
            viewport.source = id
            viewport.order = order
            trace("began")
        }
        viewport.location = location
        if edgeScrolling, location.y < viewport.bounds.minY + 80 {
            startScrolling(up: true, proxy: proxy)
        } else if edgeScrolling, location.y > viewport.bounds.maxY - 80 {
            startScrolling(up: false, proxy: proxy)
        } else {
            stopScrolling()
        }
        updateTarget(at: location)
    }

    private func updateTarget(at location: CGPoint) {
        guard var order = viewport.order,
              viewport.bounds.contains(location),
              let target = viewport.frames.first(where: { $0.value.contains(location) })?.key,
              order.hover(over: target) else { return }
        viewport.order = order
        withAnimation(.default) { drag = order }
        trace("moved")
    }

    private func finish(_ id: UUID, at location: CGPoint) {
        guard viewport.source == id else { return }
        defer { cancel() }
        guard viewport.bounds.contains(location) else { return }
        updateTarget(at: location)
        if let order = viewport.order, order.hasMoved, order.ids == original.ids {
            commit(order)
            trace("committed")
        }
    }

    private func cancel() {
        viewport.source = nil
        viewport.order = nil
        viewport.location = nil
        stopScrolling()
        drag = nil
    }

    private func startScrolling(up: Bool, proxy: ScrollViewProxy) {
        guard viewport.scrollingUp != up else { return }
        stopScrolling()
        viewport.scrollingUp = up
        scrollTask = Task { @MainActor in
            while !Task.isCancelled, let order = viewport.order {
                if let location = viewport.location { updateTarget(at: location) }
                scroll(up: up, order: order, proxy: proxy)
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func stopScrolling() {
        guard viewport.scrollingUp != nil else { return }
        viewport.scrollingUp = nil
        scrollTask?.cancel()
        scrollTask = nil
    }

    private func scroll(up: Bool, order: WardrobeDragOrder<UUID>, proxy: ScrollViewProxy) {
        let bounds = viewport.bounds.insetBy(dx: -32, dy: -160)
        var edge: Int?
        for (id, frame) in viewport.frames where bounds.intersects(frame) {
            guard let index = order.position(of: id) else { continue }
            edge = up ? min(edge ?? index, index) : max(edge ?? index, index)
        }
        guard let edge else { return }
        let next = up ? max(0, edge - 3) : min(order.count - 1, edge + 3)
        guard next != edge else { return }
        withAnimation { proxy.scrollTo(order[next], anchor: up ? .top : .bottom) }
    }

    private func trace(_ event: String) {
        #if DEBUG && targetEnvironment(simulator)
        if CommandLine.arguments.contains("--in-memory-wardrobe-perf") {
            Logger(subsystem: "bugod2.ItemManager", category: "WardrobeDrag").notice("\(event, privacy: .public)")
        }
        #endif
    }
}
