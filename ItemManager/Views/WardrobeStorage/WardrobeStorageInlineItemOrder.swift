import SwiftUI

@MainActor
@Observable
final class WardrobeStorageInlineItemOrder {
    private(set) var entries: [WardrobeStorageEntry]
    @ObservationIgnored let session = WardrobeReorderSession<String>()

    init(entries: [WardrobeStorageEntry]) {
        self.entries = entries
    }

    func move(_ id: String, to targetID: String) {
        guard let source = entries.firstIndex(where: { $0.id == id }),
              let target = entries.firstIndex(where: { $0.id == targetID }) else { return }
        move(from: source, to: target)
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
                .wardrobeReorderTarget(id)
                .onDrag { order.session.begin(id) }
                .accessibilityAction(named: Text("上移".appLocalized)) { order.move(id, by: -1) }
                .accessibilityAction(named: Text("下移".appLocalized)) { order.move(id, by: 1) }
        } else {
            content
        }
    }
}
