#if os(iOS)
import Foundation
import ImageIO
import WatchConnectivity

@MainActor
final class PhoneWatchWardrobeSync: NSObject, WCSessionDelegate {
    static let shared = PhoneWatchWardrobeSync()

    private let session: WCSession?
    private var wardrobe: WatchWardrobeSnapshot?
    private(set) var dialLayout: WatchDialLayout

    private override init() {
        session = WCSession.isSupported() ? .default : nil
        let defaults = WatchWardrobeSnapshot.sharedDefaults
        if let data = defaults?.data(forKey: WatchDialLayout.contextKey), let layout = WatchDialLayout.decode(data) {
            dialLayout = layout
        } else {
            let legacy = defaults?.data(forKey: WatchWardrobeSnapshot.garmentKey).flatMap { Self.makeGarmentThumbnail($0) }
            dialLayout = .legacy(legacy)
        }
        super.init()
        session?.delegate = self
        session?.activate()
    }

    func setDialLayout(_ value: WatchDialLayout) {
        guard let data = value.encoded(), let layout = WatchDialLayout.decode(data), layout != dialLayout else { return }
        dialLayout = layout
        WatchWardrobeSnapshot.sharedDefaults?.set(data, forKey: WatchDialLayout.contextKey)
        sendLatest()
    }

    func publish(_ snapshot: WatchWardrobeSnapshot) {
        wardrobe = snapshot
        sendLatest()
    }

    private func sendLatest() {
        guard let session, session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let bytes = (wardrobe ?? WidgetDataManager.shared.load().watch).flatMap { try? JSONEncoder().encode($0) }
        guard let layoutData = dialLayout.encoded() else { return }
        let garment = dialLayout.placements.first { $0.id == .garment }?.imageData
        let current = session.applicationContext
        guard current[WatchWardrobeSnapshot.contextKey] as? Data != bytes ||
                current[WatchDialLayout.contextKey] as? Data != layoutData else { return }
        var context: [String: Any] = [WatchDialLayout.contextKey: layoutData]
        context[WatchWardrobeSnapshot.contextKey] = bytes
        context[WatchWardrobeSnapshot.garmentKey] = garment
        try? session.updateApplicationContext(context)
    }

    nonisolated static func makeGarmentThumbnail(_ data: Data, slot: WatchDialSlot = .garment) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let sizes = slot == .garment ? [144, 120, 100, 80, 64, 48] : [100, 84, 68, 54, 42]
        for maxPixels in sizes {
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels
            ] as CFDictionary) else { return nil }
            let bytes = NSMutableData()
            guard let output = CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(output, image, nil)
            if CGImageDestinationFinalize(output), bytes.length <= slot.maximumBytes {
                return bytes as Data
            }
        }
        return nil
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.sendLatest() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.sendLatest() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
#endif
