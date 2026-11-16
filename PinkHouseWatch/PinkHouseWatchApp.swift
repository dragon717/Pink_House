import SwiftUI
import WatchConnectivity
import WidgetKit
import ImageIO

@main
struct PinkHouseWatchApp: App {
    @StateObject private var connection = WatchWardrobeConnection()
    @AppStorage("pinkHouseDialPalette") private var palette = DialPalette.onyx
    @State private var showOptions = false
    @State private var showWardrobe = false

    var body: some Scene {
        WindowGroup {
            DialView(palette: palette, garment: connection.garment)
                .ignoresSafeArea()
                .onTapGesture { showOptions = true }
                .accessibilityAction(named: Text("表盘设置")) { showOptions = true }
                .sheet(isPresented: $showOptions) {
                    List {
                        Picker("表盘颜色", selection: $palette) {
                            ForEach(DialPalette.allCases, id: \.self) { color in
                                Label {
                                    Text(color.title)
                                } icon: {
                                    Circle().fill(color.highlight).frame(width: 12, height: 12)
                                }
                                .tag(color)
                            }
                        }
                        Button("衣橱速览") {
                            showOptions = false
                            showWardrobe = true
                        }
                    }
                }
                .sheet(isPresented: $showWardrobe) {
                    WardrobeSummary(snapshot: connection.snapshot)
                }
                .onOpenURL { url in
                    guard url.scheme == "pinkhouse-watch", url.host == "wardrobe" else { return }
                    showOptions = false
                    showWardrobe = true
                }
        }
    }
}

private struct WardrobeSummary: View {
    let snapshot: WatchWardrobeSnapshot?

    var body: some View {
        List {
            if let snapshot {
                LabeledContent("衣橱件数", value: snapshot.wardrobeCount.formatted())
                LabeledContent("待付尾款", value: snapshot.pendingCount.formatted())
                if let date = snapshot.nextDate(on: .now) {
                    LabeledContent("下次尾款") {
                        Text(date, format: .dateTime.month().day())
                    }
                } else {
                    Text("没有已安排的尾款日期").foregroundStyle(.secondary)
                }
            } else {
                Text("打开 iPhone 上的少女心愿，等候衣橱同步。").foregroundStyle(.secondary)
            }
        }
    }
}

@MainActor
private final class WatchWardrobeConnection: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var snapshot = WatchWardrobeSnapshot.load()
    @Published private(set) var garment: CGImage?

    override init() {
        garment = Self.decodeGarment(WatchWardrobeSnapshot.sharedDefaults?.data(forKey: WatchWardrobeSnapshot.garmentKey))
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    private func receive(snapshotData: Data?, garmentData: Data?) {
        guard let snapshotData, let incoming = WatchWardrobeSnapshot.decode(snapshotData),
              let defaults = WatchWardrobeSnapshot.sharedDefaults else { return }
        if snapshot != incoming {
            defaults.set(snapshotData, forKey: WatchWardrobeSnapshot.contextKey)
            snapshot = incoming
            WidgetCenter.shared.reloadTimelines(ofKind: WatchWardrobeSnapshot.widgetKind)
        }

        let boundedData = garmentData.flatMap { $0.count <= WatchWardrobeSnapshot.maximumGarmentBytes ? $0 : nil }
        if defaults.data(forKey: WatchWardrobeSnapshot.garmentKey) != boundedData {
            let image = Self.decodeGarment(boundedData)
            defaults.set(image == nil ? nil : boundedData, forKey: WatchWardrobeSnapshot.garmentKey)
            garment = image
        }
    }

    nonisolated private static func decodeGarment(_ data: Data?) -> CGImage? {
        guard let data, data.count <= WatchWardrobeSnapshot.maximumGarmentBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 176
        ] as CFDictionary)
    }

    nonisolated private func receive(_ context: [String: Any]) {
        let snapshot = context[WatchWardrobeSnapshot.contextKey] as? Data
        let garment = context[WatchWardrobeSnapshot.garmentKey] as? Data
        Task { @MainActor in self.receive(snapshotData: snapshot, garmentData: garment) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        receive(applicationContext)
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if state == .activated { receive(session.receivedApplicationContext) }
    }
}
