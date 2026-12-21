import SwiftUI

/// 本地收藏标签（对应 Android 原版 `data/TagFavorites.kt`）：最新在前、上限 60。
@MainActor
final class TagFavorites: ObservableObject {
    static let shared = TagFavorites()

    @Published private(set) var items: [String] = []
    private let defaults = UserDefaults.standard
    private let limit = 60

    private init() {
        items = defaults.stringArray(forKey: PrefsKeys.tagFavorites) ?? []
    }

    func contains(_ tag: String) -> Bool {
        items.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
    }

    func toggle(_ tag: String) {
        let name = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        if let index = items.firstIndex(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            items.remove(at: index)
        } else {
            items.insert(name, at: 0)
            if items.count > limit { items = Array(items.prefix(limit)) }
        }
        defaults.set(items, forKey: PrefsKeys.tagFavorites)
    }

    func remove(_ tag: String) {
        let name = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        items.removeAll { $0.caseInsensitiveCompare(name) == .orderedSame }
        defaults.set(items, forKey: PrefsKeys.tagFavorites)
    }
}
