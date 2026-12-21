import CoreImage
import UIKit
import PexiovCore

/// 把译文气泡嵌回漫画页（对应原版 `MangaPageImage.typeset` 的本地排版部分）：
/// 采样气泡边角背景色覆盖原字，再按横排 / 竖排自动缩放字号绘制译文。
enum MangaRenderer {
    private static let ciContext = CIContext(options: [.workingColorSpace: CGColorSpaceCreateDeviceRGB()])

    static func render(image: UIImage, bubbles: [MangaBubble]) -> UIImage? {
        guard !bubbles.isEmpty else { return image }
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0, width * height <= 6_000_000 else { return nil }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        let ciImage = CIImage(cgImage: cgImage)

        return renderer.image { context in
            image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
            let cgContext = context.cgContext
            for bubble in bubbles {
                let pixelRect = CGRect(
                    x: CGFloat(bubble.box.left) * CGFloat(width) / 1000,
                    y: CGFloat(bubble.box.top) * CGFloat(height) / 1000,
                    width: CGFloat(bubble.box.width) * CGFloat(width) / 1000,
                    height: CGFloat(bubble.box.height) * CGFloat(height) / 1000
                )
                guard pixelRect.width >= 4, pixelRect.height >= 4 else { continue }
                let colors = backgroundColors(
                    image: ciImage,
                    pixelRect: pixelRect,
                    imageHeight: CGFloat(height)
                )
                let expanded = pixelRect.insetBy(dx: -1.5, dy: -1.5)
                let radius = min(expanded.width, expanded.height) * 0.12
                let path = UIBezierPath(roundedRect: expanded, cornerRadius: radius)
                colors.background.setFill()
                path.fill()
                drawText(
                    bubble,
                    in: pixelRect,
                    color: colors.foreground,
                    imageSize: CGSize(width: width, height: height)
                )
            }
            _ = cgContext
        }
    }

    private static func backgroundColors(
        image: CIImage,
        pixelRect: CGRect,
        imageHeight: CGFloat
    ) -> (background: UIColor, foreground: UIColor) {
        let ciRect = CGRect(
            x: pixelRect.minX,
            y: imageHeight - pixelRect.maxY,
            width: pixelRect.width,
            height: pixelRect.height
        )
        let corners: [CGPoint] = [
            CGPoint(x: ciRect.minX + 2, y: ciRect.minY + 2),
            CGPoint(x: ciRect.maxX - 5, y: ciRect.minY + 2),
            CGPoint(x: ciRect.minX + 2, y: ciRect.maxY - 5),
            CGPoint(x: ciRect.maxX - 5, y: ciRect.maxY - 5),
        ]
        var totalR = 0.0
        var totalG = 0.0
        var totalB = 0.0
        var samples = 0
        let sampleSize = 3.0
        for corner in corners {
            let sample = CGRect(x: corner.x, y: corner.y, width: sampleSize, height: sampleSize).intersection(ciRect)
            guard !sample.isNull, sample.width > 0, sample.height > 0 else { continue }
            guard let filter = CIFilter(
                name: "CIAreaAverage",
                parameters: [
                    kCIInputImageKey: image,
                    kCIInputExtentKey: CIVector(cgRect: sample),
                ]
            ), let output = filter.outputImage else { continue }
            var bitmap = [UInt8](repeating: 0, count: 4)
            ciContext.render(
                output,
                toBitmap: &bitmap,
                rowBytes: 4,
                bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                format: .RGBA8,
                colorSpace: CGColorSpaceCreateDeviceRGB()
            )
            totalR += Double(bitmap[0])
            totalG += Double(bitmap[1])
            totalB += Double(bitmap[2])
            samples += 1
        }
        let r = samples > 0 ? totalR / Double(samples) / 255 : 1
        let g = samples > 0 ? totalG / Double(samples) / 255 : 1
        let b = samples > 0 ? totalB / Double(samples) / 255 : 1
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        let background = UIColor(red: r, green: g, blue: b, alpha: 1)
        let foreground = luminance > 0.55 ? UIColor.black : UIColor.white
        return (background, foreground)
    }

    private static func drawText(
        _ bubble: MangaBubble,
        in rect: CGRect,
        color: UIColor,
        imageSize: CGSize
    ) {
        let text = bubble.text
        guard !text.isEmpty else { return }
        let hasCJK = text.unicodeScalars.contains { scalar in
            (0x3000...0x9FFF).contains(scalar.value) || (0xAC00...0xD7AF).contains(scalar.value)
        }
        let vertical = bubble.vertical && hasCJK
        let maxSize = min(imageSize.width, imageSize.height) * (bubble.bold ? 0.052 : 0.039)
        let maxFont = max(10, maxSize)
        let inset = rect.insetBy(dx: 1, dy: 1)
        guard inset.width > 2, inset.height > 2 else { return }
        if vertical, drawVertical(text: text, in: inset, color: color, bold: bubble.bold, maxFont: maxFont) {
            return
        }
        drawHorizontal(text: text, in: inset, color: color, bold: bubble.bold, maxFont: maxFont)
    }

    private static func drawHorizontal(
        text: String,
        in rect: CGRect,
        color: UIColor,
        bold: Bool,
        maxFont: CGFloat
    ) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byCharWrapping
        style.lineSpacing = 1
        var size = maxFont
        while size >= 6 {
            let font = UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: style,
            ]
            let attributed = NSAttributedString(string: text, attributes: attributes)
            let bounding = attributed.boundingRect(
                with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            if bounding.width <= rect.width + 0.5, bounding.height <= rect.height + 0.5 {
                let drawRect = CGRect(
                    x: rect.minX,
                    y: rect.midY - bounding.height / 2,
                    width: rect.width,
                    height: bounding.height
                )
                attributed.draw(
                    with: drawRect,
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )
                return
            }
            size -= 1
        }
        let font = UIFont.systemFont(ofSize: 6, weight: bold ? .bold : .regular)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style,
        ]
        NSAttributedString(string: text, attributes: attributes).draw(
            with: rect,
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
    }

    private static func drawVertical(
        text: String,
        in rect: CGRect,
        color: UIColor,
        bold: Bool,
        maxFont: CGFloat
    ) -> Bool {
        let characters = Array(text)
        guard !characters.isEmpty else { return true }
        var size = maxFont
        while size >= 6 {
            let font = UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
            let cell = size * 1.06
            let maxColumns = max(1, Int(rect.width / cell))
            let maxRows = max(1, Int(rect.height / cell))
            if characters.count <= maxColumns * maxRows {
                let columns = min(maxColumns, Int(ceil(Double(characters.count) / Double(maxRows))))
                let blockWidth = CGFloat(columns) * cell
                let startX = rect.minX + (rect.width - blockWidth) / 2
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: color,
                ]
                for (index, character) in characters.enumerated() {
                    if character.isNewline { continue }
                    let column = index / maxRows
                    let row = index % maxRows
                    let cellRect = CGRect(
                        x: startX + CGFloat(columns - 1 - column) * cell,
                        y: rect.minY + CGFloat(row) * cell,
                        width: cell,
                        height: cell
                    )
                    let string = String(character)
                    let stringSize = (string as NSString).size(withAttributes: attributes)
                    let point = CGPoint(
                        x: cellRect.midX - stringSize.width / 2,
                        y: cellRect.midY - stringSize.height / 2
                    )
                    (string as NSString).draw(at: point, withAttributes: attributes)
                }
                return true
            }
            size -= 1
        }
        return false
    }
}
