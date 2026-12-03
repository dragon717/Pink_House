import Combine
import SwiftUI

// The main scene consumes foreground requests after its launch and migration UI allows it.
@MainActor
final class PinkHouseIntentNavigation: ObservableObject {
    static let shared = PinkHouseIntentNavigation()

    enum WardrobeAction: Equatable {
        case create
        case detail(UUID)
    }

    enum Destination {
        case page(PinkHousePage)
        case wardrobe(WardrobeAction)
    }

    struct Request: Identifiable {
        let id = UUID()
        let destination: Destination
    }

    @Published private(set) var pending: Request?

    private init() {}

    func enqueue(_ destination: Destination) throws {
        guard !ClothingEditDraftManager.shared.hasActiveEditor else {
            throw PinkHouseIntentError.finishEditing
        }
        pending = Request(destination: destination)
    }

    func take(id: UUID) -> Destination? {
        guard let pending, pending.id == id else { return nil }
        self.pending = nil
        return pending.destination
    }
}

struct PinkHouseShortcutPage: View {
    let page: PinkHousePage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭".appLocalized) { dismiss() }
                    }
                }
        }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .wardrobeSettings: WardrobeSettingsView()
        case .systemSettings, .backup: SystemSettingsView()
        case .magicTasks: UsageGuideView()
        case .themeSkins: ThemeSkinStoreView()
        case .vip: VIPCenterView()
        default: EmptyView()
        }
    }
}
