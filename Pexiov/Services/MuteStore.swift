import SwiftUI
import PexiovCore

/// 本地屏蔽（对应 Android 原版 `data/MuteStore.kt`）：只存本机，不改账号关注/收藏/远端屏蔽。
@MainActor
final class MuteStore: ObservableObject {
    static let shared = MuteStore()

    @Published private(set) var rules: MuteRules
    /// 规则版本号：每次屏蔽规则实际变化时 +1，供列表过滤缓存判断能否复用。
    private(set) var rulesRevision = 0
    private let defaults = UserDefaults.standard

    private init() {
        rules = MuteRules.decode(defaults.string(forKey: PrefsKeys.muteRules))
    }

    var entries: [MuteEntry] { rules.entries }

    func hiddenUser(_ id: Int64) -> Bool { rules.hiddenUser(id) }

    func hiddenTag(_ name: String) -> Bool { rules.hiddenTag(name) }

    func hidden(id: Int64, userId: Int64, tags: [String], novel: Bool = false) -> Bool {
        rules.hidden(id: id, userId: userId, tags: tags, novel: novel)
    }

    func contains(_ entry: MuteEntry) -> Bool { rules.contains(entry) }

    func setMuted(_ entry: MuteEntry, _ muted: Bool) {
        applyChanges([(entry, muted)])
    }

    /// 多选时只落盘/通知一次，避免列表中途多次重排。
    func applyChanges(_ changes: [(MuteEntry, Bool)]) {
        var next = rules
        for (entry, muted) in changes {
            next = next.update(entry, muted: muted)
        }
        guard next != rules else { return }
        rulesRevision += 1
        rules = next
        defaults.set(next.encode(), forKey: PrefsKeys.muteRules)
    }
}
