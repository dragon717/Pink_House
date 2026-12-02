import SwiftUI

struct ShopCatalogProductThumbnail: View {
    private static let aspectRatio: CGFloat = 3.0 / 4.0

    let reference: String?
    var mediaKey: String? = nil
    let width: CGFloat
    let cornerRadius: CGFloat
    let store: ShopCatalogStore

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        // 尺寸由图片区决定。加载占位、不同配色的原图和重试都使用同一个布局边界。
        Rectangle()
            .fill(Color.secondary.opacity(0.08))
            .frame(width: width, height: width / Self.aspectRatio)
            .overlay {
                ShopCatalogAssetImage(reference: reference, mediaKey: mediaKey, contentMode: .fit, store: store)
            }
            .clipShape(shape)
            .contentShape(shape)
    }
}
