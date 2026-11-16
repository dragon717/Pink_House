#if os(iOS)
import Foundation
import ImageIO
import WatchConnectivity

@MainActor
final class PhoneWatchWardrobeSync: NSObject, WCSessionDelegate {
    static let shared = PhoneWatchWardrobeSync()

    private let session: WCSession?
    private var wardrobe: WatchWardrobeSnapshot?
    private var garment: Data?

    private override init() {
        session = WCSession.isSupported() ? .default : nil
        garment = WatchWardrobeSnapshot.sharedDefaults?.data(forKey: WatchWardrobeSnapshot.garmentKey)
        super.init()
        session?.delegate = self
        session?.activate()
    }

    var hasGarment: Bool { garment != nil }

    func setGarment(_ data: Data?) {
        if let data, data.count > WatchWardrobeSnapshot.maximumGarmentBytes { return }
        garment = data
        WatchWardrobeSnapshot.sharedDefaults?.set(data, forKey: WatchWardrobeSnapshot.garmentKey)
        sendLatest()
    }

    func publish(_ snapshot: WatchWardrobeSnapshot) {
        wardrobe = snapshot
        sendLatest()
    }

    private func sendLatest() {
        guard let session, session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        guard let snapshot = wardrobe ?? WidgetDataManager.shared.load().watch,
              let bytes = try? JSONEncoder().encode(snapshot) else { return }
        let current = session.applicationContext
        guard current[WatchWardrobeSnapshot.contextKey] as? Data != bytes ||
                current[WatchWardrobeSnapshot.garmentKey] as? Data != garment else { return }
        var context: [String: Any] = [WatchWardrobeSnapshot.contextKey: bytes]
        context[WatchWardrobeSnapshot.garmentKey] = garment
        try? session.updateApplicationContext(context)
    }

    nonisolated static func makeGarmentThumbnail(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        for maxPixels in [176, 144, 120] {
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels
            ] as CFDictionary) else { return nil }
            let bytes = NSMutableData()
            guard let output = CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(output, image, nil)
            if CGImageDestinationFinalize(output), bytes.length <= WatchWardrobeSnapshot.maximumGarmentBytes {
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
