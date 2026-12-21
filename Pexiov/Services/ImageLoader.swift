import UIKit
import CryptoKit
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

    func image(for url: String) -> UIImage? {
        cache.object(forKey: url as NSString)
    }

    func store(_ image: UIImage, for url: String, cost: Int) {
        cache.setObject(image, forKey: url as NSString, cost: cost)
    }

    func removeAll() {
        cache.removeAllObjects()
    }
}

/// 远程图片加载（自写图片缓存，对应 Coil + 带 Referer 的图片请求）。
/// 内存 NSCache + 磁盘缓存（Caches/PexiovImages），所有 i.pximg.net 请求都带 Referer + 桌面 UA。
actor ImageLoader {
    static let shared = ImageLoader()
    nonisolated static let memoryCache = MemoryImageCache()

    /// 同步读内存缓存（视图初始化 / 缓存命中直出用）。
    nonisolated static func cachedImage(for urlString: String) -> UIImage? {
        guard !urlString.isEmpty else { return nil }
        return memoryCache.image(for: urlString)
    }

    private let session: URLSession
    private let fileManager = FileManager.default

    private static let diskDirectory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("PexiovImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 120
        config.urlCache = URLCache(memoryCapacity: 24 * 1024 * 1024, diskCapacity: 200 * 1024 * 1024)
        config.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: config)
    }

    /// 原始图片数据（给卡片素材与预览两段加载用）。
    func rawData(for urlString: String) async throws -> Data {
        guard !urlString.isEmpty, let url = URL(string: urlString) else {
            throw PixivError.message(I18n.t("无效图片地址"))
        }
        var request = URLRequest(url: url)
        request.setValue(AuthCore.userAgentsDesktop, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivError.http(code)
        }
        return data
    }

    func image(for urlString: String) async -> SendableImage? {
        guard !urlString.isEmpty else { return nil }
        if let cached = Self.memoryCache.image(for: urlString) { return SendableImage(value: cached) }
        let diskURL = Self.diskDirectory.appendingPathComponent(Self.fileName(for: urlString))
        if let data = try? Data(contentsOf: diskURL), let image = UIImage(data: data) {
            Self.memoryCache.store(image, for: urlString, cost: data.count)
            return SendableImage(value: image)
        }
        do {
            let data = try await rawData(for: urlString)
            try? data.write(to: diskURL, options: .atomic)
            guard let image = UIImage(data: data) else { return nil }
            Self.memoryCache.store(image, for: urlString, cost: data.count)
            return SendableImage(value: image)
        } catch {
            return nil
        }
    }

    func clearMemory() {
        Self.memoryCache.removeAll()
    }

    func clearDisk() {
        Self.memoryCache.removeAll()
        try? fileManager.removeItem(at: Self.diskDirectory)
        try? fileManager.createDirectory(at: Self.diskDirectory, withIntermediateDirectories: true)
        URLCache.shared.removeAllCachedResponses()
    }

    func diskCacheSize() -> Int64 {
        guard let files = try? fileManager.contentsOfDirectory(at: Self.diskDirectory, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for f in files {
            let size = (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            total += Int64(size)
        }
        return total
    }

    nonisolated static func fileName(for urlString: String) -> String {
        let digest = SHA256.hash(data: Data(urlString.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
