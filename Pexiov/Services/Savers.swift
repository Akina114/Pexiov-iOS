import Foundation
import Photos
import UniformTypeIdentifiers
import PexiovCore

/// PhotoKit 对象不是 Sendable：跨 change block 传递时套一层 @unchecked Sendable 包装。
private final class PhotoAlbumRef: @unchecked Sendable {
    let collection: PHAssetCollection

    init(_ collection: PHAssetCollection) {
        self.collection = collection
    }
}

private final class PhotoAssetRef: @unchecked Sendable {
    let asset: PHAsset

    init(_ asset: PHAsset) {
        self.asset = asset
    }
}

private final class PhotoSaveInfo: @unchecked Sendable {
    var assetIdentifier: String?
    var addedToAlbum = false
}

private final class AlbumIdentifierBox: @unchecked Sendable {
    var identifier: String?
}

/// 执行一次 PhotoKit 变更事务并等待完成。
private func runPhotoChanges(_ changeBlock: @escaping @Sendable () -> Void) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        PHPhotoLibrary.shared().performChanges(changeBlock) { success, error in
            if success {
                continuation.resume()
            } else {
                continuation.resume(throwing: error ?? PixivError.message(L10n.commonCouldnTSave))
            }
        }
    }
}

/// 系统相册里的「Pexiov」相簿：首次保存时新建，之后复用；被用户删除或改名后下次保存自动重建。
@MainActor
private enum PexiovAlbum {
    static let title = "Pexiov"
    private static var cachedIdentifier: String?

    /// 缓存失效（相簿被删/改名或写入失败时调用），下次保存重新查找或创建。
    static func invalidate() {
        cachedIdentifier = nil
    }

    /// 取当前可写的「Pexiov」相簿；没有就创建。
    static func currentAlbum() async -> PhotoAlbumRef? {
        if let cachedIdentifier,
           let cached = fetchCollection(identifier: cachedIdentifier) {
            return PhotoAlbumRef(cached)
        }
        if let existing = findExisting() {
            cachedIdentifier = existing.localIdentifier
            return PhotoAlbumRef(existing)
        }
        guard let createdID = await createAlbum(),
              let created = fetchCollection(identifier: createdID) else {
            return nil
        }
        cachedIdentifier = createdID
        return PhotoAlbumRef(created)
    }

    private static func fetchCollection(identifier: String) -> PHAssetCollection? {
        PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [identifier], options: nil).firstObject
    }

    private static func findExisting() -> PHAssetCollection? {
        let result = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        for index in 0..<result.count {
            let collection = result.object(at: index)
            if collection.localizedTitle == title {
                return collection
            }
        }
        return nil
    }

    private static func createAlbum() async -> String? {
        let albumTitle = title
        let box = AlbumIdentifierBox()
        do {
            try await runPhotoChanges {
                let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: albumTitle)
                box.identifier = request.placeholderForCreatedAssetCollection.localIdentifier
            }
        } catch {
            return nil
        }
        if let identifier = box.identifier, fetchCollection(identifier: identifier) != nil {
            return identifier
        }
        // 个别情况下占位标识取不到：按标题再查一次兜底。
        return findExisting()?.localIdentifier
    }
}

/// 保存原图到系统相册（对应原版 `data/ImageSaver.kt`：MediaStore → PHPhotoLibrary）。
/// 有读写权限时同时把照片归入「Pexiov」相簿；权限不足时退回只写入系统照片图库。
enum ImageSaver {

    static func saveToGallery(url: String, fileName: String) async -> Result<Void, Error> {
        guard let u = URL(string: url) else {
            return .failure(PixivError.message(L10n.commonInvalidUrl2))
        }
        var request = URLRequest(url: u)
        request.setValue(AuthCore.userAgentsDesktop, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
        do {
            let (data, response) = try await AppHTTP.imageSession.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                throw PixivError.http(code)
            }
            guard !data.isEmpty else {
                throw PixivError.message(L10n.commonEmptyResponse)
            }
            let uti = photoUTI(for: fileName)

            // 新建相簿需要读写权限；用户只允许「添加」或拒绝读写时，仍把照片写入图库但不进相簿。
            let writeStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            if writeStatus == .authorized || writeStatus == .limited {
                try await saveWithAlbum(data: data, uti: uti, fileName: fileName)
            } else {
                let addStatus = PHPhotoLibrary.authorizationStatus(for: .addOnly)
                guard addStatus == .authorized || addStatus == .limited else {
                    throw PixivError.message(L10n.downloadNoPermissionToAddTo)
                }
                try await addAsset(data: data, uti: uti, fileName: fileName, album: nil)
            }
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// 保存已经编码好的 GIF（动图保存 GIF 用）：写入相册并尽量归入「Pexiov」相簿。
    static func saveGIF(data: Data, fileName: String) async -> Result<Void, Error> {
        guard !data.isEmpty else {
            return .failure(PixivError.message(L10n.commonEmptyResponse))
        }
        do {
            let writeStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            if writeStatus == .authorized || writeStatus == .limited {
                try await saveWithAlbum(data: data, uti: UTType.gif.identifier, fileName: fileName)
            } else {
                let addStatus = PHPhotoLibrary.authorizationStatus(for: .addOnly)
                guard addStatus == .authorized || addStatus == .limited else {
                    throw PixivError.message(L10n.downloadNoPermissionToAddTo)
                }
                try await addAsset(data: data, uti: UTType.gif.identifier, fileName: fileName, album: nil)
            }
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// 保存**原图**：依次尝试 candidates 里的地址（原图扩展名不确定），第一个成功的就留下。
    static func saveOriginal(candidates: [String], fileNameBase: String) async -> Result<Void, Error> {
        if candidates.isEmpty {
            return .failure(PixivError.message(L10n.commonNoOriginalImageUrlAvailable))
        }
        var last: Error?
        for url in candidates {
            let ext = PixivOriginal.guessedExtension(url)
            let result = await saveToGallery(url: url, fileName: "\(fileNameBase).\(ext)")
            if case .success = result {
                return result
            }
            last = result.failureError
        }
        return .failure(last ?? PixivError.message(L10n.commonCouldnTDownloadOriginalImage))
    }

    private static func photoUTI(for fileName: String) -> String {
        let ext = (fileName as NSString).pathExtension.lowercased()
        switch ext {
        case "png": return UTType.png.identifier
        case "gif": return UTType.gif.identifier
        default: return UTType.jpeg.identifier
        }
    }

    /// 写入系统相册并归入「Pexiov」相簿；相簿路径失败时保证照片仍写入图库（不丢图）。
    private static func saveWithAlbum(data: Data, uti: String, fileName: String) async throws {
        var lastError: Error?
        for _ in 0..<2 {
            let album = await PexiovAlbum.currentAlbum()
            do {
                try await addAsset(data: data, uti: uti, fileName: fileName, album: album)
                return
            } catch {
                lastError = error
                await PexiovAlbum.invalidate()
                // 相簿本身就没拿到（不是写入失败）时不再重试建相簿，直接走只写图库的降级路径。
                if album == nil { break }
            }
        }
        do {
            try await addAsset(data: data, uti: uti, fileName: fileName, album: nil)
        } catch {
            throw lastError ?? error
        }
    }

    /// 写入一张照片；传入 album 时在同一事务里加入相簿。
    /// 若事务成功但相簿在保存瞬间已失效没挂上，照片仍在图库，再补挂一次。
    private static func addAsset(data: Data, uti: String, fileName: String, album: PhotoAlbumRef?) async throws {
        let info = PhotoSaveInfo()
        try await runPhotoChanges {
            let creation = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.uniformTypeIdentifier = uti
            options.originalFilename = fileName
            creation.addResource(with: .photo, data: data, options: options)
            guard let placeholder = creation.placeholderForCreatedAsset else { return }
            info.assetIdentifier = placeholder.localIdentifier
            if let album {
                if let albumRequest = PHAssetCollectionChangeRequest(for: album.collection) {
                    albumRequest.addAssets([placeholder] as NSArray)
                    info.addedToAlbum = true
                }
            }
        }
        guard album != nil, !info.addedToAlbum else { return }
        await PexiovAlbum.invalidate()
        if let identifier = info.assetIdentifier,
           let fresh = await PexiovAlbum.currentAlbum() {
            try? await attachExistingAsset(identifier: identifier, album: fresh)
        }
    }

    private static func attachExistingAsset(identifier: String, album: PhotoAlbumRef) async throws {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = assets.firstObject else { return }
        let ref = PhotoAssetRef(asset)
        try await runPhotoChanges {
            if let albumRequest = PHAssetCollectionChangeRequest(for: album.collection) {
                albumRequest.addAssets([ref.asset] as NSArray)
            }
        }
    }
}

/// 把小说正文存成 txt（对应原版 `NovelSaver`：iOS 写到「文件」App 可见的 Documents/NexioPixiv）。
enum NovelSaver {

    @MainActor
    static func saveText(fileName: String, subDir: String = "", text: String) async -> Result<Void, Error> {
        var docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NexioPixiv", isDirectory: true)
        if !subDir.isEmpty {
            docs = docs.appendingPathComponent(subDir, isDirectory: true)
        }
        do {
            try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
            let file = docs.appendingPathComponent(fileName)
            try text.write(to: file, atomically: true, encoding: .utf8)
            return .success(())
        } catch {
            return .failure(error)
        }
    }
}
