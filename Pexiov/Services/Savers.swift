import Foundation
import Photos
import UniformTypeIdentifiers
import PexiovCore

/// 保存原图到系统相册（对应原版 `data/ImageSaver.kt`：MediaStore → PHPhotoLibrary）。
enum ImageSaver {

    static func saveToGallery(url: String, fileName: String) async -> Result<Void, Error> {
        guard let u = URL(string: url) else {
            return .failure(PixivError.message(I18n.t("无效地址")))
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
                throw PixivError.message(I18n.t("空响应"))
            }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                throw PixivError.message(I18n.t("没有相册写入权限"))
            }
            let ext = (fileName as NSString).pathExtension.lowercased()
            let uti: String
            switch ext {
            case "png": uti = UTType.png.identifier
            case "gif": uti = UTType.gif.identifier
            default: uti = UTType.jpeg.identifier
            }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                PHPhotoLibrary.shared().performChanges({
                    let creation = PHAssetCreationRequest.forAsset()
                    let options = PHAssetResourceCreationOptions()
                    options.uniformTypeIdentifier = uti
                    options.originalFilename = fileName
                    creation.addResource(with: .photo, data: data, options: options)
                }, completionHandler: { success, error in
                    if success {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: error ?? PixivError.message(I18n.t("保存失败")))
                    }
                })
            }
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// 保存**原图**：依次尝试 candidates 里的地址（原图扩展名不确定），第一个成功的就留下。
    static func saveOriginal(candidates: [String], fileNameBase: String) async -> Result<Void, Error> {
        if candidates.isEmpty {
            return .failure(PixivError.message(I18n.t("没有可用的原图地址")))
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
        return .failure(last ?? PixivError.message(I18n.t("原图下载失败")))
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
