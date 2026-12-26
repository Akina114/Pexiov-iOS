import Foundation
import UIKit
import CoreGraphics
import ImageIO
import CryptoKit
import os
import PexiovCore

/// 跨 actor 边界传递的 UIImage 包装（UIImage 在严格并发下按不可变值传递）。
struct SendableImage: @unchecked Sendable {
    let value: UIImage
}

/// 线程安全的内存图片缓存：允许视图在主线程同步读取，缓存命中时不闪 placeholder。
final class MemoryImageCache: @unchecked Sendable {
    private let cache = NSCache<NSString, UIImage>()

    init() {
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    func image(for key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func store(_ image: UIImage, for key: String, cost: Int) {
        cache.setObject(image, forKey: key as NSString, cost: cost)
    }

    func removeAll() {
        cache.removeAllObjects()
    }
}

/// 远程图片加载（自写图片缓存，对应 Coil + 带 Referer 的图片请求）。
/// 内存 NSCache（按解码后字节计成本）+ 磁盘缓存（Caches/PexiovImages，带容量上限），
/// 所有 i.pximg.net 请求都带 Referer + 桌面 UA。
actor ImageLoader {
    static let shared = ImageLoader()
    nonisolated static let memoryCache = MemoryImageCache()

    /// 同步读内存缓存（视图初始化 / 缓存命中直出用）。
    nonisolated static func cachedImage(for urlString: String, maxPixel: Int? = nil) -> UIImage? {
        guard !urlString.isEmpty else { return nil }
        return memoryCache.image(for: cacheKey(for: urlString, maxPixel: maxPixel))
    }

    /// 内存缓存键：同一 URL 按目标像素区分（不同显示尺寸各自缓存）。
    nonisolated static func cacheKey(for urlString: String, maxPixel: Int?) -> String {
        guard let maxPixel, maxPixel > 0 else { return urlString }
        return "\(urlString)|\(maxPixel)"
    }

    nonisolated static let diskDirectory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("PexiovImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// 纯网络会话：磁盘缓存由 `DiskImageCache` 单独管理，不再叠一层 URLCache 把同一张图存两份。
    /// 走 `.pixivImage` 节流通道：全应用共享图片并发上限，429 时整通道冷却重试。
    private static let networkSession = AppHTTP.cachedImageNetworkSession

    private var imageTasks: [String: Task<SendableImage?, Never>] = [:]
    private var dataTasks: [String: Task<Data, Error>] = [:]

    /// 原始图片数据（给卡片素材与预览两段加载用）。
    /// 磁盘缓存优先；同一 URL 的并发请求共享同一个下载/读取任务。
    func rawData(for urlString: String, referer: String? = nil) async throws -> Data {
        guard !urlString.isEmpty, URL(string: urlString) != nil else {
            throw PixivError.message(I18n.t("无效图片地址"))
        }
        let taskKey = referer.map { "\(urlString)|\($0)" } ?? urlString
        if let existing = dataTasks[taskKey] {
            return try await existing.value
        }
        let task = Task.detached(priority: .userInitiated) {
            try await ImageLoader.loadData(urlString: urlString, referer: referer)
        }
        dataTasks[taskKey] = task
        do {
            let data = try await task.value
            dataTasks.removeValue(forKey: taskKey)
            return data
        } catch {
            dataTasks.removeValue(forKey: taskKey)
            throw error
        }
    }

    /// 解码后的图片：按 `maxPixel` 下采样（nil 则保持原尺寸）并在后台立即解码，
    /// 避免首次绘制时在主线程解码大图；同一 (URL, maxPixel) 的并发请求共享同一任务。
    func image(for urlString: String, maxPixel: Int? = nil, referer: String? = nil) async -> SendableImage? {
        guard !urlString.isEmpty else { return nil }
        let key = Self.cacheKey(for: urlString, maxPixel: maxPixel)
        if let cached = Self.memoryCache.image(for: key) {
            return SendableImage(value: cached)
        }
        let taskKey = "\(key)|\(referer ?? "")"
        let task: Task<SendableImage?, Never>
        if let existing = imageTasks[taskKey] {
            task = existing
        } else {
            let newTask = Task.detached(priority: .userInitiated) { () -> SendableImage? in
                do {
                    let data = try await ImageLoader.shared.rawData(for: urlString, referer: referer)
                    await ImageWorkLimiter.shared.acquire()
                    let image = ImageLoader.decode(data: data, maxPixel: maxPixel)
                    await ImageWorkLimiter.shared.release()
                    guard let image else { return nil }
                    ImageLoader.memoryCache.store(image, for: key, cost: ImageLoader.decodedCost(of: image))
                    return SendableImage(value: image)
                } catch {
                    return nil
                }
            }
            imageTasks[taskKey] = newTask
            task = newTask
        }
        let result = await task.value
        imageTasks.removeValue(forKey: taskKey)
        guard !Task.isCancelled else { return nil }
        return result
    }

    func clearMemory() {
        Self.memoryCache.removeAll()
    }

    func clearDisk() {
        Self.memoryCache.removeAll()
        DiskImageCache.removeAll()
        AppHTTP.cleanLegacyCachesIfNeeded()
    }

    func diskCacheSize() -> Int64 {
        DiskImageCache.totalBytes()
    }

    // MARK: - 解码 / 读取（在 actor 外执行）

    /// 用 ImageIO 按目标像素下采样并立即解码（内存缓存成本按解码后字节计）。
    nonisolated static func decode(data: Data, maxPixel: Int?) -> UIImage? {
        if let maxPixel, maxPixel > 0 {
            guard let cg = ImageProcessing.downsampledImage(from: data, maxPixel: maxPixel) else { return nil }
            return UIImage(cgImage: cg)
        }
        // 无目标尺寸：仍走 ImageIO 的缩略图管线（按 EXIF 方向旋转、原尺寸不放大、立即解码），
        // 避免主线程首次绘制时再解码原图。
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = props?[kCGImagePropertyPixelWidth] as? Int ?? 0
        let height = props?[kCGImagePropertyPixelHeight] as? Int ?? 0
        let maxSide = max(width, height)
        if maxSide > 0 {
            guard let cg = ImageProcessing.downsampledImage(from: data, maxPixel: maxSide) else { return nil }
            return UIImage(cgImage: cg)
        }
        let options: [CFString: Any] = [kCGImageSourceShouldCacheImmediately: true]
        guard let cg = CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// 解码后的位图字节数（宽 × 高 × 4），当作 NSCache 的成本。
    nonisolated static func decodedCost(of image: UIImage) -> Int {
        if let cg = image.cgImage {
            return cg.width * cg.height * 4
        }
        let w = Int((image.size.width * image.scale).rounded())
        let h = Int((image.size.height * image.scale).rounded())
        return max(1, w * h * 4)
    }

    /// FANBOX 图片需带 fanbox.cc 的 Referer；其余 pixiv 图片继续用 pixiv.net。
    nonisolated static func defaultReferer(for url: URL) -> String {
        let host = url.host?.lowercased() ?? ""
        let path = url.path.lowercased()
        if host == "fanbox.cc" || host.hasSuffix(".fanbox.cc") {
            return "https://www.fanbox.cc/"
        }
        let isPximg = host == "pximg.net" || host.hasSuffix(".pximg.net")
        if isPximg, path.contains("/fanbox/") {
            return "https://www.fanbox.cc/"
        }
        return "https://www.pixiv.net/"
    }

    /// 读磁盘缓存 → 不存在则走网络；成功后写回磁盘缓存。
    nonisolated static func loadData(urlString: String, referer: String? = nil) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw PixivError.message(I18n.t("无效图片地址"))
        }
        let diskURL = diskDirectory.appendingPathComponent(fileName(for: urlString))
        if let cached = DiskImageCache.read(at: diskURL) {
            return cached
        }
        var request = URLRequest(url: url)
        request.setValue(AuthCore.userAgentsDesktop, forHTTPHeaderField: "User-Agent")
        request.setValue(referer ?? defaultReferer(for: url), forHTTPHeaderField: "Referer")
        let (data, response) = try await networkSession.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivError.http(code)
        }
        DiskImageCache.write(data, to: diskURL)
        return data
    }

    nonisolated static func fileName(for urlString: String) -> String {
        let digest = SHA256.hash(data: Data(urlString.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// 图片 CPU 处理并发闸门：CardCache 的预览/倒影构建与 ImageLoader 的解码共用，
/// 既避免在 actor 内串行卡住所有图片，也限制并发路数不至于打满全部核心。
actor ImageWorkLimiter {
    static let shared = ImageWorkLimiter(limit: max(2, min(4, ProcessInfo.processInfo.activeProcessorCount - 1)))

    private let limit: Int
    private var active = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) {
        self.limit = max(1, limit)
    }

    func acquire() async {
        if active < limit {
            active += 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func release() {
        if waiters.isEmpty {
            active -= 1
        } else {
            // 直接把名额交给最早等待者，active 保持不变。
            let next = waiters.removeFirst()
            next.resume()
        }
    }
}

/// 图片磁盘缓存：`Caches/PexiovImages/<sha256(url)>` 存原始字节，
/// 总容量上限 256MB；超出时按最近访问时间（读/写都会更新 mtime）淘汰最久未用的文件。
enum DiskImageCache {
    static let limitBytes: Int64 = 256 * 1024 * 1024
    private static let trimTargetBytes: Int64 = limitBytes * 4 / 5
    /// 目录总字节数的近似值；-1 表示尚未扫描过。
    private static let approxBytes = OSAllocatedUnfairLock(initialState: Int64(-1))
    private static let trimLock = OSAllocatedUnfairLock(initialState: ())

    nonisolated static func read(at fileURL: URL) -> Data? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        // 更新访问时间，供淘汰时按「最久未访问」排序。
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: fileURL.path)
        return data
    }

    nonisolated static func write(_ data: Data, to fileURL: URL) {
        let fm = FileManager.default
        let previousSize = (try? fm.attributesOfItem(atPath: fileURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            AppLog.cache.error("disk image cache write failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        let delta = Int64(data.count) - previousSize
        let known: Int64 = approxBytes.withLock { current in
            guard current >= 0 else { return current }
            current += delta
            return current
        }
        if known < 0 {
            // 首次写入：先扫描一次目录得到真实总量。
            let scanned = totalBytes()
            approxBytes.withLock { $0 = scanned }
            if scanned > limitBytes {
                trim()
            }
        } else if known > limitBytes {
            trim()
        }
    }

    nonisolated static func totalBytes() -> Int64 {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: ImageLoader.diskDirectory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for file in files {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    nonisolated static func removeAll() {
        let fm = FileManager.default
        try? fm.removeItem(at: ImageLoader.diskDirectory)
        try? fm.createDirectory(at: ImageLoader.diskDirectory, withIntermediateDirectories: true)
        approxBytes.withLock { $0 = 0 }
    }

    private nonisolated static func trim() {
        trimLock.withLock { _ in
            guard approxBytes.withLock({ $0 }) > limitBytes else { return }
            let fm = FileManager.default
            let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
            guard let files = try? fm.contentsOfDirectory(
                at: ImageLoader.diskDirectory,
                includingPropertiesForKeys: Array(keys),
                options: [.skipsHiddenFiles]
            ) else { return }
            var entries: [(url: URL, date: Date, size: Int64)] = files.compactMap { url in
                guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
                return (url, values.contentModificationDate ?? .distantPast, Int64(values.fileSize ?? 0))
            }
            var total = entries.reduce(Int64(0)) { $0 + $1.size }
            entries.sort { $0.date < $1.date }
            for entry in entries where total > trimTargetBytes {
                if (try? fm.removeItem(at: entry.url)) != nil {
                    total -= entry.size
                }
            }
            let finalTotal = total
            approxBytes.withLock { $0 = finalTotal }
        }
    }
}
