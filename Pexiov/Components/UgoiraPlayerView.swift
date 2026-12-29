import ImageIO
import SwiftUI
import UIKit
import PexiovCore

/// 解码与 LRU 缓存在 actor 内完成，不阻塞主线程；只保留最近 12 帧。
actor UgoiraFrameSource {
    private let metadata: UgoiraMetadata
    private let archive: UgoiraArchive
    private var cache: [String: SendableImage] = [:]
    private var order: [String] = []
    private var targetMaxPixel: Int?
    private let cacheLimit = 12

    init(metadata: UgoiraMetadata, archive: UgoiraArchive) {
        self.metadata = metadata
        self.archive = archive
    }

    func decode(index: Int) -> SendableImage? {
        guard metadata.frames.indices.contains(index) else { return nil }
        let name = metadata.frames[index].file
        if let cached = cache[name] { return cached }
        guard let data = try? archive.data(for: name) else { return nil }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        if targetMaxPixel == nil {
            guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = props[kCGImagePropertyPixelWidth] as? Int,
                  let height = props[kCGImagePropertyPixelHeight] as? Int,
                  let sample = try? ugoiraSampleSize(width: width, height: height) else {
                return nil
            }
            let w = (width + sample - 1) / sample
            let h = (height + sample - 1) / sample
            targetMaxPixel = max(1, max(w, h))
        }
        let maxPixel = targetMaxPixel ?? 1600
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let wrapped = SendableImage(value: UIImage(cgImage: cgImage))
        cache[name] = wrapped
        order.append(name)
        if order.count > cacheLimit {
            let old = order.removeFirst()
            cache.removeValue(forKey: old)
        }
        return wrapped
    }
}

/// 动图播放（对应原版 `ui/components/UgoiraPlayer.kt`）：
/// 下载解压后按累计帧延迟播放，点击暂停/继续，失败可重试。
@MainActor
struct UgoiraPlayerView: View {
    let illust: Illust

    @Environment(\.pexiovColors) private var colors
    @State private var source: UgoiraFrameSource?
    @State private var timeline: UgoiraTimeline?
    @State private var frame: UIImage?
    @State private var failed = false
    @State private var loading = true
    @State private var paused = false
    @State private var attempt = 0
    @State private var positionMs: Int64 = 0
    @State private var playbackID = 0

    private var loadKey: String {
        "\(illust.id)|\(attempt)"
    }

    private var playbackKey: String {
        "\(playbackID)|\(paused)|\(source == nil)"
    }

    var body: some View {
        ZStack {
            colors.surfaceVariant
            if failed {
                VStack(spacing: 8) {
                    Text(L10n.ugoiraICouldnTLoadThe)
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: L10n.commonRetry) {
                        attempt += 1
                    }
                }
                .padding(16)
            } else if let frame {
                Image(uiImage: frame)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Image(systemName: paused ? "play.fill" : "pause.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.black.opacity(0.56)))
                            .padding(10)
                    }
                }
                .allowsHitTesting(false)
            } else if loading {
                ProgressView()
                    .tint(colors.primary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard frame != nil, !failed else { return }
            Haptics.shared.impact(.light)
            paused.toggle()
        }
        .accessibilityLabel(illust.title)
        .accessibilityAddTraits(.isButton)
        .task(id: loadKey) {
            loading = true
            failed = false
            frame = nil
            source = nil
            timeline = nil
            positionMs = 0
            playbackID += 1
            do {
                let loaded = try await UgoiraService.shared.load(illustId: illust.id)
                try Task.checkCancellation()
                source = UgoiraFrameSource(metadata: loaded.metadata, archive: loaded.archive)
                timeline = UgoiraTimeline(frames: loaded.metadata.frames)
                loading = false
                playbackID += 1
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
                loading = false
            }
        }
        .task(id: playbackKey) {
            guard !paused, let source, let timeline else { return }
            let startOffset = positionMs
            let startDate = Date()
            var lastIndex = -1
            while !Task.isCancelled {
                let elapsed = startOffset + Int64(Date().timeIntervalSince(startDate) * 1000)
                let index = timeline.indexAt(elapsedMs: elapsed)
                if index != lastIndex {
                    if let image = await source.decode(index: index)?.value {
                        if Task.isCancelled { break }
                        frame = image
                        lastIndex = index
                    }
                }
                let remaining = timeline.remainingMs(elapsedMs: elapsed)
                do {
                    try await Task.sleep(nanoseconds: UInt64(max(1, remaining)) * 1_000_000)
                } catch {
                    let now = startOffset + Int64(Date().timeIntervalSince(startDate) * 1000)
                    positionMs = timeline.durationMs > 0 ? now % timeline.durationMs : 0
                    return
                }
            }
        }
    }
}
