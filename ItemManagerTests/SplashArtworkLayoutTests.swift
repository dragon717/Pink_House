import XCTest
import SwiftUI
@testable import ItemManager

final class SplashArtworkLayoutTests: XCTestCase {
    @MainActor
    func testThemeCannotOverrideSystemNavigation() {
        XCTAssertEqual(ThemeSkinSlot.allCases.count, 18, "保留历史 slot 存档结构")
        for id in ["theme_skin.sky_concert", "theme_skin.swan_dream"] {
            XCTAssertNil(ThemeSkinManager.shared.descriptor(forThemeId: id, slot: .tabBarMain))
            XCTAssertNil(ThemeSkinManager.shared.descriptor(forThemeId: id, slot: .tabBarItem))
            XCTAssertNotNil(ThemeSkinManager.shared.descriptor(forThemeId: id, slot: .sectionCard))
        }
    }

    @MainActor
    func testPortraitArtworkMatchesLaunchStoryboard() throws {
        // 用与反馈截图一致的全屏尺寸，检查启动画面贴边且切换到 Enter 页时构图一致。
        let size = CGSize(width: 393, height: 852)
        let controller = try XCTUnwrap(UIStoryboard(name: "LaunchScreen", bundle: .main).instantiateInitialViewController())
        controller.view.frame = CGRect(origin: .zero, size: size)
        controller.view.layoutIfNeeded()
        let launchImageView = try XCTUnwrap(controller.view.subviews.compactMap { $0 as? UIImageView }.first)
        XCTAssertEqual(launchImageView.frame, controller.view.bounds)
        XCTAssertEqual(launchImageView.contentMode, .scaleAspectFill)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let launch = UIGraphicsImageRenderer(size: size, format: format).image {
            controller.view.layer.render(in: $0.cgContext)
        }
        let enter = ImageRenderer(content: SplashScreenView().frame(width: size.width, height: size.height))
        enter.scale = 1
        let launchPixels = try artworkSamples(in: launch)
        let enterPixels = try artworkSamples(in: XCTUnwrap(enter.uiImage))
        let error = zip(launchPixels, enterPixels).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        XCTAssertLessThan(Double(error) / Double(launchPixels.count), 4,
                          "系统启动画面切到 Enter 页时，原图应保持大小和位置")
    }

    private func artworkSamples(in image: UIImage) throws -> [UInt8] {
        let source = try XCTUnwrap(image.cgImage)
        let width = 96, height = 140
        var pixels = [UInt8](repeating: 0, count: width * height)
        try pixels.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: width, height: height,
                                                  bitsPerComponent: 8, bytesPerRow: width,
                                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.interpolationQuality = .high
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return pixels
    }

    @MainActor
    func testRenderPreservedArtworkAcrossWindowShapes() throws {
        for (name, size) in [("phone-folded", CGSize(width: 402, height: 820)),
                             ("pad-portrait", CGSize(width: 1024, height: 1300)),
                             ("pad-landscape", CGSize(width: 1366, height: 980)),
                             ("phone-unfolded", CGSize(width: 800, height: 700))] {
            let renderer = ImageRenderer(content: SplashScreenView().frame(width: size.width, height: size.height))
            let rendered = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(rendered.size, size)
            let attachment = XCTAttachment(image: rendered)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testCompleteArtworkFitsPhonePadAndFoldedWindowSizes() {
        let sizes = [CGSize(width: 402, height: 820), CGSize(width: 820, height: 360),
                     CGSize(width: 1024, height: 1300), CGSize(width: 1366, height: 980),
                     CGSize(width: 800, height: 700), CGSize(width: 360, height: 700),
                     CGSize(width: 600, height: 900)]
        for size in sizes {
            let layout = SplashArtworkLayout(availableSize: size)
            let title = SplashArtworkRegion.title.sourceRect.size
            let wardrobe = SplashArtworkRegion.wardrobe.sourceRect.size
            let enter = SplashArtworkRegion.enter.sourceRect.size
            let width = layout.isHorizontal ? (title.width + wardrobe.width) * layout.scale + layout.spacing
                : SplashArtworkRegion.sourceSize.width * layout.scale
            let height = layout.isHorizontal ? max(wardrobe.height, title.height + enter.height + 44) * layout.scale
                : SplashArtworkRegion.sourceSize.height * layout.scale
            XCTAssertGreaterThan(layout.scale, 0)
            let reservedMargin: CGFloat = layout.isHorizontal ? 32 : 0
            XCTAssertLessThanOrEqual(width, size.width - reservedMargin + 0.01)
            XCTAssertLessThanOrEqual(height, size.height - reservedMargin + 0.01)
            if !layout.isHorizontal {
                XCTAssertEqual(min(size.width - width, size.height - height), 0, accuracy: 0.01)
            }
        }
        XCTAssertFalse(SplashArtworkLayout(availableSize: sizes[0]).isHorizontal)
        XCTAssertFalse(SplashArtworkLayout(availableSize: sizes[2]).isHorizontal)
        XCTAssertTrue(SplashArtworkLayout(availableSize: sizes[3]).isHorizontal)
        XCTAssertTrue(SplashArtworkLayout(availableSize: sizes[4]).isHorizontal)
    }
}
