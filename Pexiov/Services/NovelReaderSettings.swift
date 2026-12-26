import Foundation
import PexiovCore

/// 小说译文显示方式：原文 / 译文 / 双语对照。
enum NovelTranslationMode: String, CaseIterable {
    case original
    case translated
    case bilingual
}

/// 小说阅读器排版的持久化（对应原版 `NovelReaderSettings`）。
/// 全部存在一个 JSON 里，旧版本缺字段时按 ReaderStyle 的默认值补齐。
@MainActor
final class NovelReaderSettings: ObservableObject {
    static let shared = NovelReaderSettings()

    @Published private(set) var style: ReaderStyle

    private let defaults = UserDefaults.standard
    private let key = PrefsKeys.novelReaderStyle

    private init() {
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode(ReaderStyle.self, from: data) {
            style = decoded.sanitized()
        } else {
            style = ReaderStyle()
        }
    }

    func update(_ transform: (inout ReaderStyle) -> Void) {
        var next = style
        transform(&next)
        set(next)
    }

    func set(_ next: ReaderStyle) {
        let sanitized = next.sanitized()
        guard sanitized != style else { return }
        style = sanitized
        if let data = try? JSONEncoder().encode(sanitized) {
            defaults.set(data, forKey: key)
        }
    }

    func reset() {
        set(ReaderStyle())
    }
}
