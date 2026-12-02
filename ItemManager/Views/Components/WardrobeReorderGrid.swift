import SwiftUI
import OSLog

struct WardrobeGridDragActions {
    let moveBy: (UUID, Int) -> Void
}

private struct WardrobeItemDrag: ViewModifier {
    let id: UUID
    let actions: WardrobeGridDragActions

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .wardrobeReorderTarget(id)
            .accessibilityAction(named: Text("上移".appLocalized)) { actions.moveBy(id, -1) }
            .accessibilityAction(named: Text("下移".appLocalized)) { actions.moveBy(id, 1) }
    }
}

extension View {
    func wardrobeItemDrag(_ id: UUID, actions: WardrobeGridDragActions) -> some View {
        modifier(WardrobeItemDrag(id: id, actions: actions))
    }
}

enum WardrobeReorderAnchor: Hashable { case top }

struct WardrobeReorderGrid<Content: View>: View {
    let original: WardrobeDragOrder<UUID>
    let selection: Set<UUID>
    let columns: Int
    let statsHeight: CGFloat
    let highlightColor: Color
    let commit: (WardrobeDragOrder<UUID>) -> Void
    @ViewBuilder let content: (WardrobeGridDragActions) -> Content
    var body: some View {
        WardrobeReorderViewport(ids: original.ids, session: nil, columns: columns, reordersWithTouch: true, topInset: statsHeight,
                                topAnchor: WardrobeReorderAnchor.top, highlightColor: highlightColor,
                                scrollID: { _, id in id }, move: move) {
            content(WardrobeGridDragActions(moveBy: moveBy))
        }
    }

    private func moveBy(_ id: UUID, _ offset: Int) {
        guard let index = original.position(of: id), original.indices.contains(index + offset) else { return }
        move(id, original[index + offset])
    }

    private func move(_ id: UUID, _ target: UUID) {
        var order = original
        order.begin(id, selection: selection)
        guard order.hover(over: target) else { return }
        trace("moved")
        commit(order)
        trace("committed")
    }

    private func trace(_ event: String) {
        #if DEBUG && targetEnvironment(simulator)
        if CommandLine.arguments.contains("--in-memory-wardrobe-perf") {
            Logger(subsystem: "bugod2.ItemManager", category: "WardrobeDrag").notice("\(event, privacy: .public)")
        }
        #endif
    }
}
