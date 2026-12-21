import CoreGraphics
import ImageIO
import UIKit
import PexiovCore

/// 在 CGImage 与原版 MangaInk 使用的 ARGB 像素数组之间转换（行优先、左上为原点）。
enum MangaImageCodec {
    struct Bitmap: Sendable {
        let pixels: [UInt32]
        let width: Int
        let height: Int
    }

    static func decode(data: Data) -> Bitmap? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let width = image.width
        let height = image.height
        guard width > 0, height > 0, width * height <= 3_000_000 else { return nil }
        return pixels(from: image)
    }

    static func pixels(from image: UIImage) -> Bitmap? {
        guard let cgImage = image.cgImage else { return nil }
        return pixels(from: cgImage)
    }

    static func pixels(from cgImage: CGImage) -> Bitmap? {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0, width * height <= 16_000_000 else { return nil }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: &rgba,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        var pixels = [UInt32](repeating: 0, count: width * height)
        for i in 0..<(width * height) {
            let offset = i * 4
            let r = UInt32(rgba[offset])
            let g = UInt32(rgba[offset + 1])
            let b = UInt32(rgba[offset + 2])
            pixels[i] = 0xFF00_0000 | (r << 16) | (g << 8) | b
        }
        return Bitmap(pixels: pixels, width: width, height: height)
    }

    static func image(from pixels: [UInt32], width: Int, height: Int) -> UIImage? {
        guard width > 0, height > 0, pixels.count == width * height else { return nil }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for i in 0..<pixels.count {
            let pixel = pixels[i]
            let offset = i * 4
            rgba[offset] = UInt8((pixel >> 16) & 0xFF)
            rgba[offset + 1] = UInt8((pixel >> 8) & 0xFF)
            rgba[offset + 2] = UInt8(pixel & 0xFF)
            rgba[offset + 3] = 255
        }
        let data = Data(rgba)
        guard let provider = CGDataProvider(data: data as CFData),
              let cgImage = CGImage(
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
              ) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// 漫画嵌字渲染（对应原版 `MangaPageImage.typeset` 与 `MangaTextLayout.drawMangaText`）：
/// 用 MangaInk 规划并清理字迹，再用均衡排版算法把译文绘制回气泡。
enum MangaRenderer {
    struct RenderResult: @unchecked Sendable {
        let image: UIImage
        let plan: MangaPlan
    }

    static func typeset(image: UIImage, lettering: String) -> RenderResult? {
        guard let bubbles = try? MangaLettering.decode(raw: lettering) else { return nil }
        return typeset(image: image, bubbles: bubbles)
    }

    static func typeset(image: UIImage, bubbles: [MangaBubble]) -> RenderResult? {
        guard let cgImage = image.cgImage else { return nil }
        let w = cgImage.width
        let h = cgImage.height
        guard w > 0, h > 0, w * h <= 3_000_000,
              let bitmap = MangaImageCodec.pixels(from: cgImage),
              let ink = MangaInk(pixels: bitmap.pixels, width: w, height: h) else { return nil }
        let plan = ink.plan(bubbles)
        var output = bitmap.pixels
        var patches: [(MangaInk.Patch, MangaBubble)] = []
        for bubble in plan.placed {
            if let patch = ink.clean(bubble, into: &output) {
                patches.append((patch, bubble))
            }
        }
        guard let baseImage = MangaImageCodec.image(from: output, width: w, height: h) else { return nil }
        guard !patches.isEmpty else { return RenderResult(image: baseImage, plan: plan) }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format)
        let rendered = renderer.image { context in
            baseImage.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            let cg = context.cgContext
            for (patch, bubble) in patches {
                let area = CGRect(
                    x: CGFloat(patch.bounds.left),
                    y: CGFloat(patch.bounds.top),
                    width: CGFloat(patch.bounds.width),
                    height: CGFloat(patch.bounds.height)
                )
                guard area.width > 1, area.height > 1 else { continue }
                let hasCJK = bubble.text.unicodeScalars.contains { scalar in
                    (0x3000...0x9FFF).contains(scalar.value) || (0xAC00...0xD7AF).contains(scalar.value)
                }
                let vertical = bubble.vertical && hasCJK
                let maxSize = Float(min(w, h)) * (patch.bold ? 0.052 : 0.039)
                drawText(
                    bubble.text,
                    in: area,
                    vertical: vertical,
                    ink: patch.ink,
                    bold: patch.bold,
                    maxSize: maxSize,
                    cgContext: cg
                )
            }
        }
        return RenderResult(image: rendered, plan: plan)
    }

    private static func color(from argb: UInt32) -> UIColor {
        let a = CGFloat((argb >> 24) & 0xFF) / 255
        return UIColor(
            red: CGFloat((argb >> 16) & 0xFF) / 255,
            green: CGFloat((argb >> 8) & 0xFF) / 255,
            blue: CGFloat(argb & 0xFF) / 255,
            alpha: a == 0 ? 1 : a
        )
    }

    private static func drawText(
        _ text: String,
        in rect: CGRect,
        vertical: Bool,
        ink: UInt32,
        bold: Bool,
        maxSize: Float,
        cgContext: CGContext
    ) {
        guard !text.isEmpty else { return }
        let along = Float(vertical ? rect.height : rect.width)
        let across = Float(vertical ? rect.width : rect.height)
        let baseFont = UIFont.systemFont(
            ofSize: CGFloat(MangaTextLayoutEngine.em),
            weight: bold ? .bold : .regular
        )
        let measure: (String) -> Float = { piece in
            Float((piece as NSString).size(withAttributes: [.font: baseFont]).width) / MangaTextLayoutEngine.em
        }
        guard let layout = MangaTextLayoutEngine.layout(
            text: text,
            vertical: vertical,
            along: along,
            across: across,
            maxSize: maxSize,
            measure: measure
        ) else { return }
        let textColor = color(from: ink)
        let pitch = CGFloat(MangaTextLayoutEngine.pitch)
        let size = CGFloat(layout.size)
        cgContext.saveGState()
        cgContext.clip(to: rect)
        if vertical {
            let glyphLines = layout.lines.map { MangaTextLayoutEngine.splitGlyphs($0) }
            let columns = CGFloat(glyphLines.count)
            for (lineIndex, glyphs) in glyphLines.enumerated() {
                let columnOffset = (CGFloat(lineIndex) - (columns - 1) / 2) * pitch * size
                let xCenter = rect.midX - columnOffset
                let rows = CGFloat(glyphs.count)
                for (rowIndex, glyph) in glyphs.enumerated() {
                    guard !glyph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                    let yCenter = rect.midY + (CGFloat(rowIndex) - (rows - 1) / 2) * size
                    drawVerticalGlyph(
                        glyph,
                        center: CGPoint(x: xCenter, y: yCenter),
                        size: size,
                        color: textColor,
                        bold: bold,
                        cgContext: cgContext
                    )
                }
            }
        } else {
            let lineCount = CGFloat(layout.lines.count)
            for (index, line) in layout.lines.enumerated() {
                let centerY = rect.midY + (CGFloat(index) - (lineCount - 1) / 2) * pitch * size
                drawHorizontalLine(
                    line,
                    center: CGPoint(x: rect.midX, y: centerY),
                    size: size,
                    along: rect.width,
                    color: textColor,
                    bold: bold
                )
            }
        }
        cgContext.restoreGState()
    }

    private static func drawHorizontalLine(
        _ line: String,
        center: CGPoint,
        size: CGFloat,
        along: CGFloat,
        color: UIColor,
        bold: Bool
    ) {
        var font = UIFont.systemFont(ofSize: max(size, 1), weight: bold ? .bold : .regular)
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        var textSize = (line as NSString).size(withAttributes: attributes)
        let scale = min(1, along / max(textSize.width, 0.1), size / max(textSize.height, 0.1))
        if scale < 1 {
            font = UIFont.systemFont(ofSize: max(size * scale, 1), weight: bold ? .bold : .regular)
            attributes[.font] = font
            textSize = (line as NSString).size(withAttributes: attributes)
        }
        let point = CGPoint(x: center.x - textSize.width / 2, y: center.y - textSize.height / 2)
        (line as NSString).draw(at: point, withAttributes: attributes)
    }

    private static func drawVerticalGlyph(
        _ glyph: String,
        center: CGPoint,
        size: CGFloat,
        color: UIColor,
        bold: Bool,
        cgContext: CGContext
    ) {
        guard let ch = glyph.first else { return }
        let rotated = MangaTextLayoutEngine.turnCharacters.contains(ch)
        let corner = MangaTextLayoutEngine.cornerCharacters.contains(ch)
        var attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: max(size, 1), weight: bold ? .bold : .regular),
            .foregroundColor: color,
        ]
        let baseSize = (glyph as NSString).size(withAttributes: attributes)
        let cell = max(size, baseSize.width, baseSize.height)
        let fontScale = size / max(cell, 1)
        attributes[.font] = UIFont.systemFont(
            ofSize: max(size * fontScale, 1),
            weight: bold ? .bold : .regular
        )
        let textSize = (glyph as NSString).size(withAttributes: attributes)
        var offset = CGPoint.zero
        if corner {
            offset = CGPoint(x: size * 0.23, y: -size * 0.23)
        }
        cgContext.saveGState()
        cgContext.translateBy(x: center.x + offset.x, y: center.y + offset.y)
        if rotated {
            cgContext.rotate(by: .pi / 2)
        }
        (glyph as NSString).draw(
            at: CGPoint(x: -textSize.width / 2, y: -textSize.height / 2),
            withAttributes: attributes
        )
        cgContext.restoreGState()
    }
}
