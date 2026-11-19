//
//  AsyncDownsampledImage.swift
//  ItemManager
//
//  Created by 少女心愿 Dev on 2/10/26.
//

import SwiftUI

/// A view that asynchronously loads and downsamples an image to the specified size.
/// Optimized for memory usage and list performance.
struct AsyncDownsampledImage<Content: View, Placeholder: View>: View {
    let fileName: String
    let targetSize: CGSize
    let content: (UIImage) -> Content
    let placeholder: () -> Placeholder
    
    private struct Request: Equatable {
        let fileName: String
        let size: CGSize
    }
    @State private var loaded: (request: Request, image: UIImage)?
    
    init(
        fileName: String,
        targetSize: CGSize,
        @ViewBuilder content: @escaping (UIImage) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.fileName = fileName
        self.targetSize = targetSize
        self.content = content
        self.placeholder = placeholder
    }
    
    var body: some View {
        let request = Request(fileName: fileName, size: targetSize)
        Group {
            if let loaded, loaded.request == request {
                content(loaded.image)
            } else {
                placeholder()
            }
        }
        .task(id: request) {
            if let cached = ImageManager.shared.cachedImage(fileName: fileName, targetSize: targetSize) {
                loaded = (request, cached)
                return
            }
            guard let image = await ImageManager.shared.loadImageAsync(fileName: fileName, targetSize: targetSize),
                  !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) { loaded = (request, image) }
        }
    }
}

// Convenience init for common usage
extension AsyncDownsampledImage where Content == Image, Placeholder == Color {
    init(fileName: String, size: CGSize) {
        self.init(
            fileName: fileName,
            targetSize: size,
            content: { uiImage in
                Image(uiImage: uiImage)
                    .resizable()
            },
            placeholder: {
                Color.gray.opacity(0.1)
            }
        )
    }
}
