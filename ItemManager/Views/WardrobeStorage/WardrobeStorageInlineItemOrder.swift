import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class WardrobeStorageInlineItemOrder {
    private(set) var entries: [WardrobeStorageEntry]
    @ObservationIgnored private var draggingID: String?

    init(entries: [WardrobeStorageEntry]) {
        self.entries = entries
    }

    func beginDrag(_ id: String) -> NSItemProvider {
        draggingID = id
        let provider = NSItemProvider()
        provider.registerDataRepresentation(for: .plainText, visibility: .ownProcess) { completion in
            completion(Data(id.utf8), nil)
            return nil
        }
        return provider
    }

    func finishDrag(at targetID: String) -> Bool {
        guard let draggingID else { return false }
        self.draggingID = nil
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
                .onDrag { order.beginDrag(id) }
                .onDrop(of: [.plainText], delegate: WardrobeStorageItemDrop(targetID: id, order: order))
                .accessibilityAction(named: Text("上移".appLocalized)) { order.move(id, by: -1) }
                .accessibilityAction(named: Text("下移".appLocalized)) { order.move(id, by: 1) }
        } else {
            content
        }
    }
}

private struct WardrobeStorageItemDrop: DropDelegate {
    let targetID: String
    let order: WardrobeStorageInlineItemOrder

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        order.finishDrag(at: targetID)
    }
}
