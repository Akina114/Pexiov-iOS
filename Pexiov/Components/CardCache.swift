import Foundation
import CoreGraphics
import PexiovCore

/// 预览阶段素材：64px 模糊位图 + 由它取出的信息区主色。
final class CardPreview: @unchecked Sendable {
    let image: CGImage
    let infoColor: RGBAColor

    init(image: CGImage, infoColor: RGBAColor) {
        self.image = image
        self.infoColor = infoColor
    }

    var byteSize: Int { image.width * image.height * 4 }
}

/// 完整素材：封面位图 + 倒影位图 + 信息区底色，三者同时就绪才算加载成功。
final class CardArtwork: @unchecked Sendable {
    let image: CGImage
    let reflection: CGImage
    let infoColor: RGBAColor

    init(image: CGImage, reflection: CGImage, infoColor: RGBAColor) {
        self.image = image
        self.reflection = reflection
        self.infoColor = infoColor
    }

    var byteSize: Int {
        image.width * image.height * 4 + reflection.width * reflection.height * 4
    }
}

/// 卡片素材缓存 + 并发限流（对应原版 `CardCache`）：
/// 两段加载：先 64px 预览（色块先回来淡入），再 512px 完整素材（倒影 + 主色就绪后整卡淡入）。
actor CardCache {
    static let shared = CardCache()

    private let cache = NSCache<NSString, CardArtwork>()
    private let previewCache = NSCache<NSString, CardPreview>()

    init() {
        cache.totalCostLimit = 28 * 1024 * 1024
        previewCache.totalCostLimit = 4 * 1024 * 1024
    }

    func peek(_ url: String) -> CardArtwork? {
        cache.object(forKey: url as NSString)
    }

    func peekPreview(_ url: String) -> CardPreview? {
        previewCache.object(forKey: url as NSString)
    }

    func put(_ artwork: CardArtwork, for url: String) {
        cache.setObject(artwork, forKey: url as NSString, cost: artwork.byteSize)
        previewCache.removeObject(forKey: url as NSString)
    }

    func putPreview(_ preview: CardPreview, for url: String) {
        previewCache.setObject(preview, forKey: url as NSString, cost: preview.byteSize)
    }

    /// 先回预览（命中缓存则跳过），通过 onPreview 在主线程回调；再拿完整素材。
    func load(
        url: String,
        onPreview: @MainActor @Sendable @escaping (CardPreview) -> Void
    ) async -> CardArtwork? {
        if url.isEmpty { return nil }
        if let hit = cache.object(forKey: url as NSString) { return hit }
        let data: Data
        do {
            data = try await ImageLoader.shared.rawData(for: url)
        } catch {
            return nil
        }
        if Task.isCancelled { return nil }
        if previewCache.object(forKey: url as NSString) == nil {
            if let preview = Self.buildPreview(data: data) {
                previewCache.setObject(preview, forKey: url as NSString, cost: preview.byteSize)
                await onPreview(preview)
            }
        }
        if Task.isCancelled { return nil }
        guard let artwork = Self.buildArtwork(data: data) else { return nil }
        cache.setObject(artwork, forKey: url as NSString, cost: artwork.byteSize)
        previewCache.removeObject(forKey: url as NSString)
        return artwork
    }

    func clear() {
        cache.removeAllObjects()
        previewCache.removeAllObjects()
    }

    private static func buildPreview(data: Data) -> CardPreview? {
        guard let image = ImageProcessing.downsampledImage(from: data, maxPixel: 64) else { return nil }
        let w = image.width
        let h = image.height
        guard var pixels = ImageProcessing.pixels(from: image, width: w, height: h) else { return nil }
        ImageProcessing.blurInPlace(&pixels, width: w, height: h, radius: 1)
        guard let out = ImageProcessing.makeCGImage(pixels: pixels, width: w, height: h) else { return nil }
        return CardPreview(image: out, infoColor: ImageProcessing.dominantCardColor(pixels: pixels))
    }

    private static func buildArtwork(data: Data) -> CardArtwork? {
        guard let image = ImageProcessing.downsampledImage(from: data, maxPixel: ImageProcessing.artworkSizePx) else {
            return nil
        }
        let small = ImageProcessing.centerCropResize(image, size: ImageProcessing.reflectionSizePx)
        let reflection = ImageProcessing.createIllustReflectionFromSmall(small) ?? small
        let smallPixels = ImageProcessing.pixels(from: small, width: ImageProcessing.reflectionSizePx, height: ImageProcessing.reflectionSizePx) ?? []
        let info = ImageProcessing.dominantCardColor(pixels: smallPixels)
        return CardArtwork(image: image, reflection: reflection, infoColor: info)
    }
}
