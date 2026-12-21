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
/// 同一 URL 的并发请求共享一个加载任务（不重复下载、不重复解码）；
/// 解码 / 倒影合成在 actor 外的图片并发闸门（ImageWorkLimiter）内并行执行，不再被 actor 串行化。
actor CardCache {
    static let shared = CardCache()

    /// 一次加载的等待者：取消后不再派发预览（避免已消失/已换图的卡片收到旧预览）。
    private final class Waiter: @unchecked Sendable {
        private let lock = NSLock()
        private var active = true
        private let notify: @MainActor @Sendable (CardPreview) -> Void

        init(_ notify: @escaping @MainActor @Sendable (CardPreview) -> Void) {
            self.notify = notify
        }

        func cancel() {
            lock.lock()
            active = false
            lock.unlock()
        }

        func deliver(_ preview: CardPreview) {
            lock.lock()
            let shouldNotify = active
            active = false
            lock.unlock()
            guard shouldNotify else { return }
            let notify = self.notify
            Task { @MainActor in notify(preview) }
        }
    }

    private struct InFlight {
        let id: UUID
        let task: Task<CardArtwork?, Never>
        var waiters: [Waiter] = []
        var preview: CardPreview?
    }

    private let cache = NSCache<NSString, CardArtwork>()
    private let previewCache = NSCache<NSString, CardPreview>()
    private var inFlight: [String: InFlight] = [:]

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

        let waiter = Waiter(onPreview)
        let task: Task<CardArtwork?, Never>
        if var existing = inFlight[url] {
            existing.waiters.append(waiter)
            if let preview = existing.preview {
                waiter.deliver(preview)
            }
            inFlight[url] = existing
            task = existing.task
        } else {
            let id = UUID()
            let newTask = Self.makeTask(url: url, id: id)
            inFlight[url] = InFlight(id: id, task: newTask, waiters: [waiter])
            task = newTask
        }

        let result = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            waiter.cancel()
        }
        guard !Task.isCancelled else { return nil }
        return result
    }

    /// 共享加载流水线：下载（URL 级去重）→ 64px 预览 → 512px 完整素材，CPU 段受并发闸门限流。
    private static func makeTask(url: String, id: UUID) -> Task<CardArtwork?, Never> {
        Task.detached(priority: .userInitiated) { () -> CardArtwork? in
            let cache = CardCache.shared
            let data: Data
            do {
                data = try await ImageLoader.shared.rawData(for: url)
            } catch {
                await cache.finish(url: url, id: id, artwork: nil)
                return nil
            }

            await ImageWorkLimiter.shared.acquire()
            if Task.isCancelled {
                await ImageWorkLimiter.shared.release()
                await cache.finish(url: url, id: id, artwork: nil)
                return nil
            }
            let preview = Self.buildPreview(data: data)
            await ImageWorkLimiter.shared.release()
            if let preview {
                await cache.publishPreview(url: url, id: id, preview: preview)
            }

            await ImageWorkLimiter.shared.acquire()
            if Task.isCancelled {
                await ImageWorkLimiter.shared.release()
                await cache.finish(url: url, id: id, artwork: nil)
                return nil
            }
            let artwork = Self.buildArtwork(data: data)
            await ImageWorkLimiter.shared.release()
            await cache.finish(url: url, id: id, artwork: artwork)
            return artwork
        }
    }

    private func publishPreview(url: String, id: UUID, preview: CardPreview) {
        if previewCache.object(forKey: url as NSString) == nil {
            previewCache.setObject(preview, forKey: url as NSString, cost: preview.byteSize)
        }
        guard var entry = inFlight[url], entry.id == id else { return }
        entry.preview = preview
        let waiters = entry.waiters
        entry.waiters.removeAll()
        inFlight[url] = entry
        for waiter in waiters {
            waiter.deliver(preview)
        }
    }

    private func finish(url: String, id: UUID, artwork: CardArtwork?) {
        if let artwork {
            cache.setObject(artwork, forKey: url as NSString, cost: artwork.byteSize)
            previewCache.removeObject(forKey: url as NSString)
        }
        if let entry = inFlight[url], entry.id == id {
            inFlight.removeValue(forKey: url)
        }
    }

    func clear() {
        cache.removeAllObjects()
        previewCache.removeAllObjects()
        for entry in inFlight.values {
            entry.task.cancel()
        }
        inFlight.removeAll()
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
