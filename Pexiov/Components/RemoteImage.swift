import SwiftUI
import UIKit
import PexiovCore

/// 带缓存的远程图片视图（自写图片缓存的 SwiftUI 入口）。
@MainActor
struct RemoteImage<Placeholder: View>: View {
    let url: String
    var contentMode: ContentMode = .fill
    @ViewBuilder var placeholder: () -> Placeholder

    @State private var image: UIImage?

    init(url: String, contentMode: ContentMode = .fill, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.url = url
        self.contentMode = contentMode
        self.placeholder = placeholder
        // 内存缓存命中时同步直出，避免先闪一帧 placeholder。
        _image = State(initialValue: ImageLoader.cachedImage(for: url))
    }

    var body: some View {
        ZStack {
            placeholder()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            }
        }
        .task(id: url) {
            if let cached = ImageLoader.cachedImage(for: url) {
                if image !== cached { image = cached }
                return
            }
            image = nil
            guard !url.isEmpty else { return }
            guard let loaded = await ImageLoader.shared.image(for: url)?.value else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                image = loaded
            }
        }
    }
}

extension RemoteImage where Placeholder == Color {
    init(url: String, contentMode: ContentMode = .fill) {
        self.init(url: url, contentMode: contentMode) { Color.clear }
    }
}
