import SwiftUI
import UIKit
import PexiovCore

/// 带缓存的远程图片视图（自写图片缓存的 SwiftUI 入口）。
/// `maxPixel` 非空时按目标像素用 ImageIO 下采样解码，避免整张原图进内存、也避免绘制时在主线程解码。
@MainActor
struct RemoteImage<Placeholder: View>: View {
    let url: String
    var contentMode: ContentMode = .fill
    var maxPixel: Int? = nil
    var referer: String? = nil
    @ViewBuilder var placeholder: () -> Placeholder

    @State private var image: UIImage?

    init(
        url: String,
        contentMode: ContentMode = .fill,
        maxPixel: Int? = nil,
        referer: String? = nil,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.contentMode = contentMode
        self.maxPixel = maxPixel
        self.referer = referer
        self.placeholder = placeholder
        // 内存缓存命中时同步直出，避免先闪一帧 placeholder。
        _image = State(initialValue: ImageLoader.cachedImage(for: url, maxPixel: maxPixel))
    }

    private var loadKey: String {
        "\(url)#\(maxPixel ?? 0)#\(referer ?? "")"
    }

    var body: some View {
        ZStack {
            placeholder()
            if let image {
                // `.fill` 的图片会按原图比例上报超过提议尺寸的大小；若直接放进 ZStack，
                // 会反向撑大外层网格/容器。用 Color.clear 只接受提议尺寸，图片仅作为 overlay 绘制并裁切。
                Color.clear
                    .overlay {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: contentMode)
                    }
                    .clipped()
                    .transition(.opacity)
            }
        }
        .task(id: loadKey) {
            if let cached = ImageLoader.cachedImage(for: url, maxPixel: maxPixel) {
                if image !== cached { image = cached }
                return
            }
            image = nil
            guard !url.isEmpty else { return }
            guard let loaded = await ImageLoader.shared.image(
                for: url,
                maxPixel: maxPixel,
                referer: referer
            )?.value else { return }
            // 共享加载任务不会随本视图取消而中断；返回后要自己确认没被取消（url/maxPixel 已变）。
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                image = loaded
            }
        }
    }
}

extension RemoteImage where Placeholder == Color {
    init(
        url: String,
        contentMode: ContentMode = .fill,
        maxPixel: Int? = nil,
        referer: String? = nil
    ) {
        self.init(url: url, contentMode: contentMode, maxPixel: maxPixel, referer: referer) { Color.clear }
    }
}
