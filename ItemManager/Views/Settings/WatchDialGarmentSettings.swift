#if os(iOS)
import SwiftUI
import SwiftData

struct WatchDialGarmentSettings: View {
    @State private var showingPicker = false
    @State private var hasGarment = PhoneWatchWardrobeSync.shared.hasGarment

    var body: some View {
        AdaptiveSection(header: "Apple Watch 表盘") {
            Button {
                showingPicker = true
            } label: {
                Label(hasGarment ? "更换表盘裙装" : "从衣橱选择裙装", systemImage: "applewatch")
            }
            .adaptiveRow(showDivider: hasGarment)

            if hasGarment {
                Button("移除表盘裙装", role: .destructive) {
                    PhoneWatchWardrobeSync.shared.setGarment(nil)
                    hasGarment = false
                }
                .adaptiveRow(showDivider: false)
            }
        }
        .sheet(isPresented: $showingPicker, onDismiss: {
            hasGarment = PhoneWatchWardrobeSync.shared.hasGarment
        }) {
            WatchDialGarmentPicker()
        }
    }
}

private struct WatchDialGarmentPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Clothing> { $0.deletedAt == nil },
           sort: \Clothing.purchaseDate, order: .reverse) private var clothing: [Clothing]
    @State private var query = ""
    @State private var selection: Clothing?
    @State private var selectedPhoto: String?
    @State private var imageData: Data?
    @State private var isPreparing = false

    var body: some View {
        NavigationStack {
            Group {
                if let selection {
                    VStack(spacing: 16) {
                        if isPreparing {
                            ProgressView("正在从商品图抠出裙装…")
                        } else if let imageData, let image = UIImage(data: imageData) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 156, height: 156)
                                .accessibilityLabel(selection.name)
                            Button("用在表盘") {
                                PhoneWatchWardrobeSync.shared.setGarment(imageData)
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                        } else {
                            Text("没能从这张商品图提取裙装。请选择背景更干净的商品图。")
                                .multilineTextAlignment(.center)
                        }
                        if selection.imagePaths.count > 1 {
                            ScrollView(.horizontal) {
                                HStack(spacing: 8) {
                                    ForEach(Array(selection.imagePaths.enumerated()), id: \.offset) { index, photo in
                                        Button {
                                            selectedPhoto = photo
                                            imageData = nil
                                            isPreparing = true
                                        } label: {
                                            AsyncDownsampledImage(fileName: photo, size: CGSize(width: 48, height: 48))
                                                .scaledToFill()
                                                .frame(width: 48, height: 48)
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                                .overlay {
                                                    RoundedRectangle(cornerRadius: 8)
                                                        .strokeBorder(selectedPhoto == photo ? Color.accentColor : .clear, lineWidth: 2)
                                                }
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(Text("商品图 \(index + 1)"))
                                        .disabled(selectedPhoto == photo)
                                    }
                                }
                            }
                            .scrollIndicators(.hidden)
                        }
                        Button("重新挑选商品") {
                            self.selection = nil
                            selectedPhoto = nil
                            imageData = nil
                        }
                    }
                    .padding()
                    .task(id: selectedPhoto) {
                        if let selectedPhoto { await prepare(selection, photo: selectedPhoto) }
                    }
                } else {
                    let choices = clothing.filter {
                        !$0.isDeleted && !$0.imagePaths.isEmpty &&
                            WardrobeStorageCategory.classify(name: $0.name, types: $0.types, accessories: $0.accessories) == .wardrobe &&
                            (query.isEmpty || $0.name.localizedStandardContains(query))
                    }
                    List {
                        if choices.isEmpty {
                            Text("没有可用的商品图").foregroundStyle(.secondary)
                        }
                        ForEach(choices) { item in
                            Button(item.name) {
                                selectedPhoto = item.imagePaths.first
                                isPreparing = true
                                selection = item
                            }
                        }
                    }
                    .searchable(text: $query, prompt: "搜索衣橱商品")
                }
            }
            .navigationTitle("表盘裙装")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func prepare(_ item: Clothing, photo: String) async {
        isPreparing = true
        defer { if !Task.isCancelled { isPreparing = false } }
        let source = WardrobeStorageImageSource(preferredCutout: nil, originals: [photo],
                                                revision: item.updatedAt.timeIntervalSince1970)
        let result = await WardrobeStorageImageResolver.resolve(source)
        guard !Task.isCancelled, result.isCutout, let data = result.data else { return }
        let thumbnail = await Task.detached(priority: .userInitiated) {
            PhoneWatchWardrobeSync.makeGarmentThumbnail(data)
        }.value
        guard !Task.isCancelled else { return }
        imageData = thumbnail
    }
}
#endif
