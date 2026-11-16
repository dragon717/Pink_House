import Foundation
import ImageIO
import UIKit
import SharedCatalog

/// 大图预览、长期入橱与相册保存共用媒体和候选引用读取。
@MainActor
enum ShopCatalogImageLoader {
    static func load(_ source: ShopCatalogImageSource,
                     mediaStore: ShopCatalogMediaStore,
                     session: URLSession,
                     fitting previewSize: CGSize? = nil,
                     retryFailedMedia: Bool = true) async throws -> UIImage {
        for key in source.mediaKeys {
            try Task.checkCancellation()
            if retryFailedMedia { mediaStore.clearSessionFailure(mediaKey: key) }
            if let url = await mediaStore.resolvedURL(mediaKey: key),
               let image = await decode(.file(url), fitting: previewSize) {
                return image
            }
        }
        for reference in source.references {
            try Task.checkCancellation()
            guard let url = ShopCatalogImageResolver.url(for: reference) else { continue }
            if url.isFileURL, let image = await decode(.file(url), fitting: previewSize) {
                return image
            }
            if ["https", "http"].contains(url.scheme?.lowercased() ?? "") {
                do {
                    let (data, response) = try await session.data(from: url)
                    if let response = response as? HTTPURLResponse,
                       (200..<300).contains(response.statusCode),
                       let image = await decode(.data(data), fitting: previewSize) { return image }
                } catch {
                    try Task.checkCancellation()
                    // 原图暂不可用时仍尝试该素材的其它候选引用。
                }
            }
        }
        try Task.checkCancellation()
        throw ShopCatalogWardrobeImageImporter.ImportError.unavailable
    }

    private enum Input: Sendable {
        case file(URL)
        case data(Data)
    }

    @concurrent
    private nonisolated static func decode(_ input: Input, fitting size: CGSize?) async -> UIImage? {
        guard !Task.isCancelled else { return nil }
        let source: CGImageSource?
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        switch input {
        case .file(let url):
            guard size != nil else { return UIImage(contentsOfFile: url.path) }
            source = CGImageSourceCreateWithURL(url as CFURL, options)
        case .data(let data):
            guard size != nil else { return UIImage(data: data) }
            source = CGImageSourceCreateWithData(data as CFData, options)
        }
        guard let size, let source,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? CGFloat, width > 0,
              let height = properties[kCGImagePropertyPixelHeight] as? CGFloat, height > 0 else { return nil }

        // EXIF 5–8 旋转后宽高互换，按实际显示方向拟合像素尺寸。
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let rotated = (5...8).contains(orientation)
        let ratio = min(1, size.width / (rotated ? height : width), size.height / (rotated ? width : height))
        let maxPixels = max(1, Int(ceil(max(width, height) * ratio)))
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels
        ] as CFDictionary), !Task.isCancelled else { return nil }
        return UIImage(cgImage: thumbnail)
    }
}
