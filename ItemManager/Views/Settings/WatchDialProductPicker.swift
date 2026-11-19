#if os(iOS)
import SwiftData
import SwiftUI
import UIKit

struct WatchDialProductPicker: View {
    let slot: WatchDialSlot
    let apply: (Data) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Clothing> { $0.deletedAt == nil },
           sort: \Clothing.purchaseDate, order: .reverse) private var clothing: [Clothing]
    @Query(sort: \CutoutItem.timestamp, order: .reverse) private var cutouts: [CutoutItem]
    @State private var query = ""
    @State private var selection: WatchDialProduct?
    @State private var selectedPhoto: WatchDialProduct.Photo?
    @State private var imageData: Data?
    @State private var isPreparing = false

    var body: some View {
        NavigationStack {
            Group {
                if let selection {
                    photoPreview(selection)
                } else {
                    productList
                }
            }
            .navigationTitle(slot == .garment ? Text("挑选裙装") : Text("挑选配件"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private var productList: some View {
        let items = WatchDialProduct.options(clothing: clothing, cutouts: cutouts, slot: slot, query: query)
        return List {
            if items.isEmpty {
                ContentUnavailableView {
                    Label("没有找到可用的商品图", systemImage: "photo")
                } description: {
                    if !query.isEmpty {
                        Text("换个关键词再试试。")
                    } else if slot == .garment {
                        Text("可挑选衣橱里附有商品图的 JSK、OP、SK 等裙装。")
                    } else {
                        Text("可挑选有商品图的小物、包包或套装配件。")
                    }
                }
                .listRowBackground(Color.clear)
            }
            ForEach(items) { item in
                Button {
                    choosePhoto(item.photos.first)
                    selection = item
                } label: {
                    HStack(spacing: 12) {
                        if let photo = item.photos.first {
                            photoTile(photo, side: 44)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).foregroundStyle(.primary)
                            Text(item.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .searchable(text: $query, prompt: "搜索衣橱商品")
    }

    private func photoPreview(_ item: WatchDialProduct) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                Text(item.title).font(.headline).multilineTextAlignment(.center)
                ZStack {
                    RoundedRectangle(cornerRadius: 20).fill(.quaternary)
                    if isPreparing {
                        ProgressView("正在抠取商品图…")
                    } else if let imageData, let image = UIImage(data: imageData) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding(16)
                            .accessibilityLabel(Text(item.title))
                    } else {
                        Text("这张图没能抠出商品。可以试试背景更干净的商品图。")
                            .font(.callout)
                            .multilineTextAlignment(.center)
                            .padding(16)
                    }
                }
                .frame(width: 204, height: 204)

                if item.photos.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(Array(item.photos.enumerated()), id: \.element.id) { index, photo in
                                Button { choosePhoto(photo) } label: {
                                    photoTile(photo, side: 52)
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 8)
                                                .strokeBorder(photo == selectedPhoto ? Color.accentColor : .clear, lineWidth: 2)
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(photo.isCutout ? Text("已有抠图") : Text("商品图 \(index + 1)"))
                                .accessibilityAddTraits(photo == selectedPhoto ? .isSelected : [])
                                .disabled(photo == selectedPhoto)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }

                Button("放到表盘", systemImage: "applewatch") {
                    guard let imageData else { return }
                    apply(imageData)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(imageData == nil || isPreparing)

                Button("重新挑选商品") {
                    selection = nil
                    choosePhoto(nil)
                }
            }
            .padding(20)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .task(id: selectedPhoto) {
            if let selectedPhoto { await prepare(item, photo: selectedPhoto) }
        }
    }

    private func photoTile(_ photo: WatchDialProduct.Photo, side: CGFloat) -> some View {
        AsyncDownsampledImage(fileName: photo.path, size: CGSize(width: side, height: side))
            .scaledToFill()
            .frame(width: side, height: side)
            .background(.quaternary)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)
    }

    private func choosePhoto(_ photo: WatchDialProduct.Photo?) {
        imageData = nil
        isPreparing = photo != nil
        selectedPhoto = photo
    }

    private func prepare(_ item: WatchDialProduct, photo: WatchDialProduct.Photo) async {
        defer { if !Task.isCancelled { isPreparing = false } }
        let source = WardrobeStorageImageSource(preferredCutout: photo.isCutout ? photo.path : nil,
                                                originals: photo.isCutout ? [] : [photo.path], revision: item.revision)
        let result = await WardrobeStorageImageResolver.resolve(source)
        guard !Task.isCancelled, result.isCutout, let data = result.data else { return }
        let slot = self.slot
        let thumbnail = await Task.detached(priority: .userInitiated) {
            PhoneWatchWardrobeSync.makeGarmentThumbnail(data, slot: slot)
        }.value
        guard !Task.isCancelled else { return }
        imageData = thumbnail
    }
}

private struct WatchDialProduct: Identifiable {
    struct Photo: Identifiable, Hashable {
        let path: String
        let isCutout: Bool
        var id: String { path }
    }

    let id: String
    let title: String
    let subtitle: String
    let photos: [Photo]
    let revision: TimeInterval

    static func options(clothing: [Clothing], cutouts: [CutoutItem], slot: WatchDialSlot, query: String) -> [Self] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let active = clothing.filter { !$0.isDeleted && $0.reservationKind != .sold }
        let entries = WardrobeStorageInventory.entries(clothings: active, cutouts: cutouts)
        return entries.flatMap { entry -> [Self] in
            guard let item = entry.clothing else { return [] }
            let isEligible = slot == .garment
                ? entry.category == .wardrobe && WardrobeStorageCategory.isSkirt(name: item.name, types: item.types)
                : entry.category == .accessories || entry.category == .bags
            var products: [Self] = []
            if isEligible, term.isEmpty || entry.searchTerms.localizedStandardContains(term) {
                let photos = photos(originals: item.imagePaths, cutout: entry.cutoutImagePath)
                if !photos.isEmpty {
                    products.append(Self(id: entry.id, title: entry.title,
                                         subtitle: slot == .garment ? (item.types.isEmpty ? "裙装" : item.types) : entry.category.title,
                                         photos: photos, revision: entry.imageRevision))
                }
            }
            if slot != .garment {
                for accessory in (item.accessoryItems ?? []).sorted(by: { $0.sortIndex < $1.sortIndex }) {
                    guard term.isEmpty || accessory.name.localizedStandardContains(term) ||
                        item.name.localizedStandardContains(term) else { continue }
                    let photos = photos(originals: accessory.imagePaths ?? [], cutout: nil)
                    guard !photos.isEmpty else { continue }
                    products.append(Self(id: "accessory/\(accessory.id)", title: accessory.name,
                                         subtitle: item.name, photos: photos, revision: entry.imageRevision))
                }
            }
            return products
        }
    }

    private static func photos(originals: [String], cutout: String?) -> [Photo] {
        var seen = Set<String>()
        return ([cutout].compactMap { $0 } + originals).compactMap { path in
            guard !path.isEmpty, seen.insert(path).inserted else { return nil }
            return Photo(path: path, isCutout: path == cutout)
        }
    }
}
#endif
