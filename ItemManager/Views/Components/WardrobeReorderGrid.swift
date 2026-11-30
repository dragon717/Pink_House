import SwiftUI
import OSLog

struct WardrobeGridDragActions {
    let begin: (UUID) -> NSItemProvider
    let moveBy: (UUID, Int) -> Void
}

struct WardrobeReorderHandle: View {
    let id: UUID
    let title: String
    let actions: WardrobeGridDragActions

    var body: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: 30, height: 30)
            .background(.regularMaterial, in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .onDrag { actions.begin(id) } preview: {
                Label(title.isEmpty ? "未命名".appLocalized : title, systemImage: "hanger")
                    .lineLimit(2)
                    .font(.subheadline.weight(.semibold))
                    .padding(12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
            .accessibilityLabel("调整顺序".appLocalized)
            .accessibilityIdentifier("wardrobe.reorder.\(id.uuidString)")
            .accessibilityAction(named: Text("上移".appLocalized)) { actions.moveBy(id, -1) }
            .accessibilityAction(named: Text("下移".appLocalized)) { actions.moveBy(id, 1) }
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
    @State private var session = WardrobeReorderSession<UUID>()

    var body: some View {
        WardrobeReorderViewport(ids: original.ids, session: session, columns: columns, topInset: statsHeight,
                                topAnchor: WardrobeReorderAnchor.top, highlightColor: highlightColor,
                                scrollID: { _, id in id }, move: move) {
            content(WardrobeGridDragActions(begin: begin, moveBy: moveBy))
        }
        .onChange(of: selection) { session.cancel() }
        .onDisappear { session.cancel() }
    }

    private func begin(_ id: UUID) -> NSItemProvider {
        trace("began")
        return session.begin(id)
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
