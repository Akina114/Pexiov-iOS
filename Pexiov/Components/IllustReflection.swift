import SwiftUI
import UIKit
import CoreGraphics
import PexiovCore

/// 卡片信息区底色（封面主色压暗 48%）。
struct RGBAColor: Hashable, Sendable {
    var r: UInt8
    var g: UInt8
    var b: UInt8
    var a: UInt8 = 255

    static let black = RGBAColor(r: 0, g: 0, b: 0)

    var color: Color {
        Color(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: Double(a) / 255)
    }
}

/// 卡片底部的「倒影玻璃」：与 Android 原版 `IllustReflection.kt` 同一套算法。
///
///  1. 中心裁方 + 缩到 96px；
///  2. 5×5 mesh 扭曲（顶点故意越界，拉出「水玻璃」鼓包）；
///  3. 饱和度 ×1.5 + 两层 30% 黑；
///  4. 三遍盒式模糊（每遍半径 8）糊成色雾；
///  5. 绘制时翻转 + DST_IN 竖直渐变（封面 2/3 高度起柔化淡入到封面底边）。
enum ImageProcessing {
    static let artworkSizePx = 512
    static let reflectionSizePx = 96

    /// 归一化 mesh 顶点（72 个数 = 6×6 个顶点 × (x, y)），与 Android 原版逐值一致，别 clamp。
    private static let reflectionMesh: [CGFloat] = [
        -0.2351, -0.0967, 0.2135, -0.1414, 0.9221, -0.0908,
        0.9221, -0.0685, 1.3027, 0.0253, 1.2351, 0.1786,
        -0.3768, 0.1851, 0.2, 0.2, 0.6615, 0.3146,
        0.9543, 0, 0.6969, 0.1911, 1, 0.2,
        0, 0.4, 0.2, 0.4, 0.0776, 0.2318,
        0.6, 0.4, 0.6615, 0.3851, 1, 0.4,
        0, 0.6, 0.1291, 0.6, 0.4, 0.6,
        0.4, 0.4304, 0.4264, 0.5792, 1.2029, 0.8188,
        -0.1192, 1, 0.6, 0.8, 0.4264, 0.8104,
        0.6, 0.8, 0.8, 0.8, 1, 0.8,
        0, 1, 0.0776, 1.0283, 0.4, 1,
        0.6, 1, 0.8, 1, 1.1868, 1.0283,
    ]

    // MARK: 解码 / 像素

    /// 用 ImageIO 直接下采样解码，避免整张原图进内存。
    static func downsampledImage(from data: Data, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// 把 CGImage 画进指定宽高的 RGBA8 缓冲（预乘 alpha）。
    static func pixels(from image: CGImage, width: Int, height: Int) -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let ok: Bool = buffer.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress,
                  let ctx = CGContext(
                      data: base,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: width * 4,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return ok ? buffer : nil
    }

    static func makeCGImage(pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    /// 中心裁成正方形再缩到 sizePx。
    static func centerCropResize(_ image: CGImage, size sizePx: Int) -> CGImage {
        let cropSize = min(image.width, image.height)
        let cropRect = CGRect(
            x: (image.width - cropSize) / 2,
            y: (image.height - cropSize) / 2,
            width: cropSize,
            height: cropSize
        )
        let cropped = image.cropping(to: cropRect) ?? image
        if let pixels = pixels(from: cropped, width: sizePx, height: sizePx),
           let out = makeCGImage(pixels: pixels, width: sizePx, height: sizePx) {
            return out
        }
        return cropped
    }

    // MARK: 倒影

    static func createIllustReflection(from source: CGImage) -> CGImage? {
        let small = centerCropResize(source, size: reflectionSizePx)
        return createIllustReflectionFromSmall(small)
    }

    static func createIllustReflectionFromSmall(_ small: CGImage) -> CGImage? {
        let size = reflectionSizePx
        guard let src = pixels(from: small, width: size, height: size) else { return nil }

        // 1) 5×5 mesh 扭曲（6×6 顶点），与 Android Canvas.drawBitmapMesh 同网格。
        // 以原图打底：mesh 越界导致的未覆盖像素保持原样，不会出现透明黑洞。
        var warped = src
        var destPts = [CGPoint](repeating: .zero, count: 36)
        for j in 0..<6 {
            for i in 0..<6 {
                let k = j * 6 + i
                let nx = reflectionMesh[k * 2]
                let ny = reflectionMesh[k * 2 + 1]
                destPts[k] = CGPoint(x: nx * CGFloat(size), y: ny * CGFloat(size))
            }
        }
        for j in 0..<5 {
            for i in 0..<5 {
                let p00 = destPts[j * 6 + i]
                let p10 = destPts[j * 6 + i + 1]
                let p01 = destPts[(j + 1) * 6 + i]
                let p11 = destPts[(j + 1) * 6 + i + 1]
                let minX = max(0, Int(floor(min(p00.x, p10.x, p01.x, p11.x))))
                let maxX = min(size - 1, Int(ceil(max(p00.x, p10.x, p01.x, p11.x))))
                let minY = max(0, Int(floor(min(p00.y, p10.y, p01.y, p11.y))))
                let maxY = min(size - 1, Int(ceil(max(p00.y, p10.y, p01.y, p11.y))))
                if minX > maxX || minY > maxY { continue }
                let bx = p10.x - p00.x, by = p10.y - p00.y
                let cx = p01.x - p00.x, cy = p01.y - p00.y
                let dx = p11.x - p10.x - p01.x + p00.x
                let dy = p11.y - p10.y - p01.y + p00.y
                for py in minY...maxY {
                    for px in minX...maxX {
                        let tx = CGFloat(px) + 0.5
                        let ty = CGFloat(py) + 0.5
                        var u: CGFloat = 0.5
                        var v: CGFloat = 0.5
                        var hit = false
                        for _ in 0..<6 {
                            let fx = p00.x + bx * u + cx * v + dx * u * v - tx
                            let fy = p00.y + by * u + cy * v + dy * u * v - ty
                            let j11 = bx + dx * v
                            let j12 = cx + dx * u
                            let j21 = by + dy * v
                            let j22 = cy + dy * u
                            let det = j11 * j22 - j12 * j21
                            if abs(det) < 1e-9 { break }
                            let du = (fx * j22 - fy * j12) / det
                            let dv = (j11 * fy - j21 * fx) / det
                            u -= du
                            v -= dv
                            if abs(fx) < 0.01 && abs(fy) < 0.01 {
                                hit = true
                                break
                            }
                        }
                        if !hit || u < -0.02 || u > 1.02 || v < -0.02 || v > 1.02 { continue }
                        let uu = min(max(u, 0), 1)
                        let vv = min(max(v, 0), 1)
                        let sx = (CGFloat(i) + uu) / 5 * CGFloat(size) - 0.5
                        let sy = (CGFloat(j) + vv) / 5 * CGFloat(size) - 0.5
                        let (r, g, b, a) = bilinearSample(src, size: size, x: sx, y: sy)
                        let out = (py * size + px) * 4
                        warped[out] = r
                        warped[out + 1] = g
                        warped[out + 2] = b
                        warped[out + 3] = a
                    }
                }
            }
        }

        // 2) 饱和度 ×1.5
        applySaturation(&warped, saturation: 1.5)
        // 3) drawColor(0x4D000000, OVERLAY) + drawColor(0x4D000000)：对黑底两次 src-over
        let darken = pow(1.0 - 77.0 / 255.0, 2)
        for idx in stride(from: 0, to: warped.count, by: 4) {
            for c in 0..<3 {
                let value = (Double(warped[idx + c]) * darken).rounded()
                warped[idx + c] = UInt8(max(0, min(255, value)))
            }
        }
        // 4) 三遍盒式模糊，半径 8（= 25 / 3）
        blurInPlace(&warped, width: size, height: size, radius: 8)
        return makeCGImage(pixels: warped, width: size, height: size)
    }

    private static func bilinearSample(_ src: [UInt8], size: Int, x: CGFloat, y: CGFloat) -> (UInt8, UInt8, UInt8, UInt8) {
        let fx = x
        let fy = y
        let x0 = Int(floor(fx))
        let y0 = Int(floor(fy))
        let tx = fx - CGFloat(x0)
        let ty = fy - CGFloat(y0)
        let xa = min(max(x0, 0), size - 1)
        let xb = min(max(x0 + 1, 0), size - 1)
        let ya = min(max(y0, 0), size - 1)
        let yb = min(max(y0 + 1, 0), size - 1)
        var out = [UInt8](repeating: 0, count: 4)
        for c in 0..<4 {
            let p00 = CGFloat(src[(ya * size + xa) * 4 + c])
            let p10 = CGFloat(src[(ya * size + xb) * 4 + c])
            let p01 = CGFloat(src[(yb * size + xa) * 4 + c])
            let p11 = CGFloat(src[(yb * size + xb) * 4 + c])
            let top = p00 + (p10 - p00) * tx
            let bottom = p01 + (p11 - p01) * tx
            let value = top + (bottom - top) * ty
            out[c] = UInt8(max(0, min(255, value.rounded())))
        }
        return (out[0], out[1], out[2], out[3])
    }

    private static func applySaturation(_ pixels: inout [UInt8], saturation: Double) {
        for idx in stride(from: 0, to: pixels.count, by: 4) {
            let a = Double(pixels[idx + 3])
            if a <= 0 { continue }
            let scale = 255.0 / max(a, 1)
            let r = Double(pixels[idx]) * scale
            let g = Double(pixels[idx + 1]) * scale
            let b = Double(pixels[idx + 2]) * scale
            let luma = 0.213 * r + 0.715 * g + 0.072 * b
            let nr = max(0, min(255, luma + (r - luma) * saturation))
            let ng = max(0, min(255, luma + (g - luma) * saturation))
            let nb = max(0, min(255, luma + (b - luma) * saturation))
            let back = a / 255.0
            pixels[idx] = UInt8((nr * back).rounded())
            pixels[idx + 1] = UInt8((ng * back).rounded())
            pixels[idx + 2] = UInt8((nb * back).rounded())
        }
    }

    // MARK: 盒式模糊

    /// 三遍可分离盒式模糊，半径 radius 每遍，边缘 clamp 取样。
    static func blurInPlace(_ pixels: inout [UInt8], width: Int, height: Int, radius: Int) {
        if radius <= 0 || width <= 0 || height <= 0 { return }
        for _ in 0..<3 {
            boxBlurPass(&pixels, width: width, height: height, radius: radius, horizontal: true)
            boxBlurPass(&pixels, width: width, height: height, radius: radius, horizontal: false)
        }
    }

    private static func boxBlurPass(_ pixels: inout [UInt8], width: Int, height: Int, radius: Int, horizontal: Bool) {
        let div = radius * 2 + 1
        let lines = horizontal ? height : width
        let len = horizontal ? width : height
        if len <= 0 { return }
        let src = pixels
        var dst = pixels

        func index(_ line: Int, _ pos: Int) -> Int {
            let p = min(max(pos, 0), len - 1)
            return (horizontal ? line * width + p : p * width + line) * 4
        }

        for line in 0..<lines {
            var s0 = 0, s1 = 0, s2 = 0, s3 = 0
            for k in -radius...radius {
                let idx = index(line, k)
                s0 += Int(src[idx])
                s1 += Int(src[idx + 1])
                s2 += Int(src[idx + 2])
                s3 += Int(src[idx + 3])
            }
            for x in 0..<len {
                let dstIdx = index(line, x)
                dst[dstIdx] = UInt8(s0 / div)
                dst[dstIdx + 1] = UInt8(s1 / div)
                dst[dstIdx + 2] = UInt8(s2 / div)
                dst[dstIdx + 3] = UInt8(s3 / div)
                let outIdx = index(line, x - radius)
                let inIdx = index(line, x + radius + 1)
                s0 += Int(src[inIdx]) - Int(src[outIdx])
                s1 += Int(src[inIdx + 1]) - Int(src[outIdx + 1])
                s2 += Int(src[inIdx + 2]) - Int(src[outIdx + 2])
                s3 += Int(src[inIdx + 3]) - Int(src[outIdx + 3])
            }
        }
        pixels = dst
    }

    // MARK: 主色

    /// 信息区底色 = 封面主色压暗 48%（取 5-bit 量化直方图里像素最多的桶）。
    static func dominantCardColor(pixels: [UInt8]) -> RGBAColor {
        struct Accum {
            var count = 0
            var r = 0
            var g = 0
            var b = 0
        }
        var histogram: [Int: Accum] = [:]
        for idx in stride(from: 0, to: pixels.count - 3, by: 4) {
            if pixels[idx + 3] < 128 { continue }
            let r = Int(pixels[idx])
            let g = Int(pixels[idx + 1])
            let b = Int(pixels[idx + 2])
            let key = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)
            var acc = histogram[key] ?? Accum()
            acc.count += 1
            acc.r += r
            acc.g += g
            acc.b += b
            histogram[key] = acc
        }
        guard let best = histogram.values.max(by: { $0.count < $1.count }), best.count > 0 else {
            return .black
        }
        let r = Double(best.r) / Double(best.count)
        let g = Double(best.g) / Double(best.count)
        let b = Double(best.b) / Double(best.count)
        let keep = 1.0 - 0.48
        return RGBAColor(
            r: UInt8(max(0, min(255, (r * keep).rounded()))),
            g: UInt8(max(0, min(255, (g * keep).rounded()))),
            b: UInt8(max(0, min(255, (b * keep).rounded())))
        )
    }
}

// MARK: - SwiftUI 绘制

private struct CropPlacement {
    let left: CGFloat
    let top: CGFloat
    let width: CGFloat
    let height: CGFloat

    /// 对齐整数像素（Android 口径：各边界取整，避免接缝处留 1px 暗线）。
    func toRect() -> CGRect {
        let l = floor(left)
        let t = floor(top)
        let r = floor(left + width)
        let b = floor(top + height)
        return CGRect(x: l, y: t, width: max(0, r - l), height: max(0, b - t))
    }
}

private func cropPlacement(sourceWidth: Int, sourceHeight: Int, destinationWidth: CGFloat, destinationHeight: CGFloat) -> CropPlacement {
    let sw = CGFloat(max(sourceWidth, 1))
    let sh = CGFloat(max(sourceHeight, 1))
    let scale = max(destinationWidth / sw, destinationHeight / sh)
    let scaledWidth = sw * scale
    let scaledHeight = sh * scale
    return CropPlacement(
        left: (destinationWidth - scaledWidth) / 2,
        top: (destinationHeight - scaledHeight) / 2,
        width: scaledWidth,
        height: scaledHeight
    )
}

/// 把「完整封面 + 倒影」画进视图区域（对应 Android 原版 IllustReflectionArtwork）。
struct IllustReflectionArtworkView: View {
    let clearImage: CGImage
    let reflectionImage: CGImage
    let bandHeight: CGFloat

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let band = min(bandHeight, max(size.height - 1, 0))
            let clearHeight = max(size.height - band, 1)
            let fadeStart = (clearHeight * 2 / 3).rounded()

            // 1) 封面：上方区域按自身比例完整显示
            let clearRect = cropPlacement(
                sourceWidth: clearImage.width,
                sourceHeight: clearImage.height,
                destinationWidth: size.width,
                destinationHeight: clearHeight
            ).toRect()

            // 2) 倒影：整幅翻转，绘制区从 fadeStart 以下淡入
            let placement = cropPlacement(
                sourceWidth: reflectionImage.width,
                sourceHeight: reflectionImage.height,
                destinationWidth: size.width,
                destinationHeight: size.height - fadeStart
            )
            let dstTop = fadeStart + placement.top
            let dstRect = CGRect(
                x: placement.left,
                y: dstTop,
                width: placement.width,
                height: placement.height
            )
            let pivotY = (fadeStart + size.height) / 2
            let flippedCenterY = 2 * pivotY - dstRect.midY

            ZStack(alignment: .topLeading) {
                Image(decorative: clearImage, scale: 1)
                    .resizable()
                    .frame(width: clearRect.width, height: clearRect.height)
                    .offset(x: clearRect.minX, y: clearRect.minY)

                // 倒影单独套渐变遮罩：fadeStart 全透明 → clearHeight 全不透明，之后保持不透明覆盖整条信息带。
                ZStack(alignment: .topLeading) {
                    Image(decorative: reflectionImage, scale: 1)
                        .resizable()
                        .frame(width: dstRect.width, height: dstRect.height)
                        .scaleEffect(x: 1, y: -1, anchor: .center)
                        .position(x: dstRect.midX, y: flippedCenterY)
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: Color.black.opacity(0.0), location: 0),
                            .init(color: Color.black.opacity(0.302), location: 1.0 / 3.0),
                            .init(color: Color.black.opacity(0.80), location: 2.0 / 3.0),
                            .init(color: Color.black.opacity(1.0), location: 1),
                        ],
                        startPoint: UnitPoint(x: 0.5, y: fadeStart / size.height),
                        endPoint: UnitPoint(x: 0.5, y: clearHeight / size.height)
                    )
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }
}
