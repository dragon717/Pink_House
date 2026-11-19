import SwiftUI
import WatchConnectivity
import WidgetKit
import ImageIO

@main
struct PinkHouseWatchApp: App {
    @StateObject private var connection = WatchWardrobeConnection()
    @AppStorage("pinkHouseDialPalette") private var palette = DialPalette.onyx
    @AppStorage("pinkHouseLastPhoneDialPalette") private var lastPhonePalette = ""
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @State private var showOptions = false
    @State private var path: [WardrobeRoute] = WatchScreenshotPreview.path

    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $path) {
                dial
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: WardrobeRoute.self) { route in
                        switch route {
                        case .wardrobe:
                            WardrobeSummary(snapshot: WatchScreenshotPreview.snapshot ?? connection.snapshot)
                                .toolbar(.visible, for: .navigationBar)
                        case .payments:
                            WardrobePayments(snapshot: WatchScreenshotPreview.snapshot ?? connection.snapshot)
                                .toolbar(.visible, for: .navigationBar)
                        }
                    }
            }
            .tint(WardrobeInk.gold)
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
                }
            }
            .onChange(of: connection.phonePalette, initial: true) { _, incoming in
                guard let incoming, lastPhonePalette != incoming.rawValue else { return }
                lastPhonePalette = incoming.rawValue
                palette = incoming
            }
            .onOpenURL { url in
                guard url.scheme == "pinkhouse-watch", url.host == "wardrobe" else { return }
                showOptions = false
                path = url.path == "/payments" ? [.wardrobe, .payments] : [.wardrobe]
            }
        }
    }

    private var dial: some View {
        let dialPalette = WatchScreenshotPreview.palette ?? palette
        return GeometryReader { geometry in
            ZStack {
                DialView(palette: dialPalette, pieces: connection.pieces)

                Button {
                    path = [.wardrobe]
                } label: {
                    Label("衣橱", systemImage: "door.left.hand.open")
                        .font(.system(size: 11, weight: .semibold, design: .serif))
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(dialPalette.edge.opacity(0.90), in: Capsule())
                        .overlay { Capsule().strokeBorder(dialPalette.metal.opacity(0.50), lineWidth: 0.7) }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(dialPalette == .rose ? .white : dialPalette.metal)
                .accessibilityLabel("衣橱速览")
                .accessibilityIdentifier("watch.dial.wardrobe")
                .position(x: geometry.size.width * 0.29, y: geometry.size.height * 0.928)
                .opacity(isLuminanceReduced ? 0 : 1)
                .allowsHitTesting(!isLuminanceReduced)
                .accessibilityHidden(isLuminanceReduced)

                Button {
                    showOptions = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 24, height: 24)
                        .background(dialPalette.edge.opacity(0.90), in: Circle())
                        .overlay { Circle().strokeBorder(dialPalette.metal.opacity(0.50), lineWidth: 0.7) }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(dialPalette == .rose ? .white : dialPalette.metal)
                .accessibilityLabel("表盘设置")
                .position(x: geometry.size.width * 0.76, y: geometry.size.height * 0.928)
                .opacity(isLuminanceReduced ? 0 : 1)
                .allowsHitTesting(!isLuminanceReduced)
                .accessibilityHidden(isLuminanceReduced)
            }
        }
        .ignoresSafeArea()
    }
}

private enum WatchScreenshotPreview {
    static var path: [WardrobeRoute] {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-watch-payments-preview") { return [.wardrobe, .payments] }
        if ProcessInfo.processInfo.arguments.contains("-watch-wardrobe-preview") { return [.wardrobe] }
        #endif
        return []
    }

    static var palette: DialPalette? {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-watch-dial-preview") { return .rose }
        #endif
        return nil
    }

    static var snapshot: WatchWardrobeSnapshot? {
        #if DEBUG && targetEnvironment(simulator)
        if !path.isEmpty || palette != nil {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            return WatchWardrobeSnapshot(pendingCount: 7, wardrobeCount: 128,
                                         upcomingDates: [3, 8, 15].compactMap { calendar.date(byAdding: .day, value: $0, to: today) },
                                         garmentCount: 78, accessoryCount: 42)
        }
        #endif
        return nil
    }
}

@MainActor
private final class WatchWardrobeConnection: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var snapshot = WatchWardrobeSnapshot.load()
    @Published private(set) var phonePalette: DialPalette?
    @Published private(set) var pieces: [WatchDialPiece] = []
    private var layout = WatchDialLayout()

    override init() {
        super.init()
        if let defaults = WatchWardrobeSnapshot.sharedDefaults {
            if let data = defaults.data(forKey: WatchDialLayout.contextKey), let saved = WatchDialLayout.decode(data) {
                phonePalette = saved.palette
                apply(saved)
            } else {
                apply(WatchDialLayout.legacy(defaults.data(forKey: WatchWardrobeSnapshot.garmentKey)))
            }
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    private func apply(_ incoming: WatchDialLayout) {
        guard layout != incoming else { return }
        if layout.placements != incoming.placements {
            pieces = incoming.placements.compactMap { placement in
                let cached = pieces.first { $0.placement.id == placement.id && $0.placement.imageData == placement.imageData }?.image
                guard let image = cached ?? Self.decodeGarment(placement.imageData) else { return nil }
                return WatchDialPiece(placement: placement, image: image)
            }
        }
        layout = incoming
    }

    private func receive(snapshotData: Data?, layoutData: Data?, garmentData: Data?) {
        guard let defaults = WatchWardrobeSnapshot.sharedDefaults else { return }
        let incoming = snapshotData.flatMap(WatchWardrobeSnapshot.decode)

        if let incoming, let snapshotData, snapshot != incoming {
            let paymentsChanged = snapshot?.pendingCount != incoming.pendingCount || snapshot?.upcomingDates != incoming.upcomingDates
            defaults.set(snapshotData, forKey: WatchWardrobeSnapshot.contextKey)
            snapshot = incoming
            if paymentsChanged {
                WidgetCenter.shared.reloadTimelines(ofKind: WatchWardrobeSnapshot.widgetKind)
            }
        }

        if let layoutData {
            guard defaults.data(forKey: WatchDialLayout.contextKey) != layoutData,
                  let incomingLayout = WatchDialLayout.decode(layoutData) else { return }
            defaults.set(layoutData, forKey: WatchDialLayout.contextKey)
            defaults.removeObject(forKey: WatchWardrobeSnapshot.garmentKey)
            apply(incomingLayout)
            if phonePalette != incomingLayout.palette { phonePalette = incomingLayout.palette }
        } else if incoming != nil {
            let legacyLayout = WatchDialLayout.legacy(garmentData)
            let legacyImage = legacyLayout.placements.first?.imageData
            guard phonePalette != nil || defaults.data(forKey: WatchWardrobeSnapshot.garmentKey) != legacyImage else { return }
            defaults.removeObject(forKey: WatchDialLayout.contextKey)
            defaults.set(legacyImage, forKey: WatchWardrobeSnapshot.garmentKey)
            apply(legacyLayout)
            phonePalette = nil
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
        let layout = context[WatchDialLayout.contextKey] as? Data
        let garment = context[WatchWardrobeSnapshot.garmentKey] as? Data
        Task { @MainActor in self.receive(snapshotData: snapshot, layoutData: layout, garmentData: garment) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        receive(applicationContext)
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if state == .activated { receive(session.receivedApplicationContext) }
    }
}
