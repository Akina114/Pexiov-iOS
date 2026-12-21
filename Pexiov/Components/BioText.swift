import SwiftUI
import PexiovCore

/// 画师简介（对应原版 `BioText.kt`）：文字里的链接（http(s):// 或 www.）标成主题色下划线，
/// 点一下交给浏览器；中文标点、成对括号不会吞进链接。
@MainActor
struct BioText: View {
    let text: String
    var maxLines: Int = 6

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Text(attributed)
            .font(.system(size: 13))
            .lineSpacing(4)
            .lineLimit(maxLines)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var attributed: AttributedString {
        var out = AttributedString()
        for segment in BioLinks.parse(text) {
            var piece = AttributedString(segment.text)
            if let urlString = segment.url, let url = URL(string: urlString) {
                piece.link = url
                piece.foregroundColor = colors.primary
                piece.underlineStyle = .single
            } else {
                piece.foregroundColor = colors.onSurfaceVariant
            }
            out += piece
        }
        return out
    }
}
