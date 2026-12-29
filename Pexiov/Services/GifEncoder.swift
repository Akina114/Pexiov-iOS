import Foundation
import ImageIO
import UniformTypeIdentifiers
import PexiovCore

/// 把动图帧按源延迟编码成循环 GIF。帧解码按最长边 1200px 下采样，避免 2000 帧时内存爆掉。
enum GifEncoder {
    static let maxPixel = 1200

    static func encode(loaded: UgoiraLoaded) throws -> Data {
        let frames = loaded.metadata.frames
        guard !frames.isEmpty else {
            throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraFrameList)
        }
        try Task.checkCancellation()
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Pexiov-ugoira-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: outputURL) }
        guard let destination = CGImageDestinationCreateWithURL(
            outputURL as CFURL,
            UTType.gif.identifier as CFString,
            frames.count,
            nil
        ) else {
            throw UgoiraError.invalid(L10n.commonGifEncodingFailed)
        }
        let globalProperties: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFLoopCount: 0,
            ],
        ]
        CGImageDestinationSetProperties(destination, globalProperties as CFDictionary)

        let sourceOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        for frame in frames {
            try Task.checkCancellation()
            try autoreleasepool {
                let frameData = try loaded.archive.data(for: frame.file)
                guard let source = CGImageSourceCreateWithData(frameData as CFData, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, sourceOptions as CFDictionary) else {
                    throw UgoiraError.invalid(L10n.commonFailedToDecodeUgoiraFrame(frame.file))
                }
                let delay = max(Double(frame.delayMs) / 1000.0, 0.02)
                let frameProperties: [CFString: Any] = [
                    kCGImagePropertyGIFDictionary: [
                        kCGImagePropertyGIFUnclampedDelayTime: delay,
                        kCGImagePropertyGIFDelayTime: delay,
                    ],
                ]
                CGImageDestinationAddImage(destination, image, frameProperties as CFDictionary)
            }
        }
        try Task.checkCancellation()
        guard CGImageDestinationFinalize(destination) else {
            throw UgoiraError.invalid(L10n.commonGifEncodingFailed)
        }
        return try Data(contentsOf: outputURL)
    }
}
