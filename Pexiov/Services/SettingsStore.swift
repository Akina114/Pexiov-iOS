import SwiftUI
import PexiovCore

/// 主页 Tab（持久化 id，不依赖索引）。
enum HomeTab: String, CaseIterable, Hashable {
    case recommend
    case ranking
    case feed
    case favorites
    case profile

    var label: String {
        switch self {
        case .recommend: return L10n.commonForYou
        case .ranking: return L10n.commonRanking
        case .feed: return L10n.commonFeed
        case .favorites: return L10n.commonSaved
        case .profile: return L10n.commonProfile
        }
    }

    var index: Int {
        switch self {
        case .recommend: return 0
        case .ranking: return 1
        case .feed: return 2
        case .favorites: return 3
        case .profile: return 4
        }
    }

    static func fromId(_ value: String?) -> HomeTab {
        guard let value, let tab = HomeTab(rawValue: value) else { return .recommend }
        return tab
    }
}

/// 外观主题：跟随系统 / 浅色 / 深色。
enum ThemeMode: String, CaseIterable, Identifiable, Hashable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return L10n.commonFollowSystem
        case .light: return L10n.settingsLight
        case .dark: return L10n.settingsDark
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// 全局开关（持久化），对应 Android 原版 `data/AppSettings.kt`（PrefsKeys → SettingsStore）。
@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    private let defaults = UserDefaults.standard

    /// 列表加载 1200px 长边图（关掉用 540px 缩略图）。
    @Published private(set) var masterImage: Bool = false
    @Published private(set) var haptic: Bool = true
    /// 打开应用时自动检查更新（GitHub Releases）。
    @Published private(set) var autoUpdateCheck: Bool = true
    /// 登录后自动把本地星标补存为 pixiv 私密收藏。
    @Published private(set) var autoSyncFavorites: Bool = true
    /// 默认启动页（下次启动生效）。
    @Published private(set) var startTab: HomeTab = .recommend
    @Published private(set) var r18Enabled: Bool = false
    @Published private(set) var r18gEnabled: Bool = false
    /// 搜索仅显示 R-18（对齐网页端 mode=r18，需要应用内网页登录态）。
    @Published private(set) var onlyR18: Bool = false
    /// 插画/小说详情评论区默认折叠。
    @Published private(set) var detailCommentsCollapsed: Bool = false
    /// 是否显示 AI 生成作品（默认显示）。
    @Published private(set) var showAi: Bool = true
    /// 1 = 单列大卡；2 ~ 5 = 非对称瀑布流列数。
    @Published private(set) var gridColumns: Int = 2
    /// 瀑布流格子的行高系数：0 紧凑 / 1 标准 / 2 宽松。
    @Published private(set) var gridRowScale: Int = 1
    /// 搜索时的最低收藏数筛选，0 = 不限。
    @Published private(set) var minBookmarks: Int = 0
    /// 搜索时的最低浏览量筛选，0 = 不限。
    @Published private(set) var minViews: Int = 0
    /// 搜索排序：0 = 热度（服务端收藏序前 30），1 = 最新（日期递减），2 = 最早（日期递增）。
    @Published private(set) var searchSort: Int = 0
    /// 搜索时间范围：0 = 全部时间，1 = 最近一周，2 = 最近一月，3 = 最近一年。
    @Published private(set) var searchPeriod: Int = 0
    /// 搜索是否按热度排序；关掉就退回日期序。
    @Published private(set) var popularSearch: Bool = true
    /// 漫画阅读方向：0 = 横向翻页，1 = 纵向连续滚动。
    @Published private(set) var readMode: Int = 0
    /// 主题模式：跟随系统 / 浅色 / 深色（默认跟随系统）。
    @Published private(set) var themeMode: ThemeMode = .system
    /// 保存原图时用「画师 - 标题 - id_p页」命名；关掉退回 pixiv_{id}_p{页}。
    @Published private(set) var renameOnSave: Bool = true
    /// 保存时按类型分目录：插画 / 漫画 / 动图。
    @Published private(set) var saveByType: Bool = true
    /// 动态页标签：追更列表 / 好P友 / 最新。
    @Published private(set) var feedShowShelf: Bool = true
    @Published private(set) var feedShowUsers: Bool = true
    @Published private(set) var feedShowNew: Bool = true
    /// 动态页列数 1...4。
    @Published private(set) var feedColumns: Int = 1

    private init() {
        masterImage = defaults.bool(forKey: PrefsKeys.masterImage)
        if defaults.object(forKey: PrefsKeys.haptic) != nil {
            haptic = defaults.bool(forKey: PrefsKeys.haptic)
        } else {
            haptic = true
        }
        if defaults.object(forKey: PrefsKeys.autoUpdateCheck) != nil {
            autoUpdateCheck = defaults.bool(forKey: PrefsKeys.autoUpdateCheck)
        } else {
            autoUpdateCheck = true
        }
        if defaults.object(forKey: PrefsKeys.autoSyncFavorites) != nil {
            autoSyncFavorites = defaults.bool(forKey: PrefsKeys.autoSyncFavorites)
        } else {
            autoSyncFavorites = true
        }
        startTab = HomeTab.fromId(defaults.string(forKey: PrefsKeys.startTab))
        let storedR18Enabled = defaults.bool(forKey: PrefsKeys.r18Enabled)
        r18Enabled = storedR18Enabled
        r18gEnabled = defaults.bool(forKey: PrefsKeys.r18gEnabled)
        if r18gEnabled { r18Enabled = true }
        onlyR18 = defaults.bool(forKey: PrefsKeys.onlyR18)
        if onlyR18 { r18Enabled = true }
        if r18Enabled != storedR18Enabled {
            defaults.set(r18Enabled, forKey: PrefsKeys.r18Enabled)
        }
        detailCommentsCollapsed = defaults.bool(forKey: PrefsKeys.detailCommentsCollapsed)
        if defaults.object(forKey: PrefsKeys.showAi) != nil {
            showAi = defaults.bool(forKey: PrefsKeys.showAi)
        } else {
            showAi = true
        }
        gridColumns = min(max(defaults.object(forKey: PrefsKeys.gridColumns) == nil ? 2 : defaults.integer(forKey: PrefsKeys.gridColumns), 1), 5)
        gridRowScale = min(max(defaults.object(forKey: PrefsKeys.gridRowScale) == nil ? 1 : defaults.integer(forKey: PrefsKeys.gridRowScale), 0), 2)
        minBookmarks = max(defaults.integer(forKey: PrefsKeys.minBookmarks), 0)
        minViews = max(defaults.integer(forKey: PrefsKeys.minViews), 0)
        searchSort = min(max(defaults.integer(forKey: PrefsKeys.searchSort), 0), 2)
        searchPeriod = min(max(defaults.integer(forKey: PrefsKeys.searchPeriod), 0), 3)
        if defaults.object(forKey: PrefsKeys.popularSearch) != nil {
            popularSearch = defaults.bool(forKey: PrefsKeys.popularSearch)
        } else {
            popularSearch = true
        }
        readMode = min(max(defaults.integer(forKey: PrefsKeys.readMode), 0), 1)
        defaults.removeObject(forKey: "monet_color")
        if let raw = defaults.string(forKey: PrefsKeys.themeMode), let stored = ThemeMode(rawValue: raw) {
            themeMode = stored
        } else if defaults.object(forKey: PrefsKeys.darkTheme) != nil {
            // 旧版只有手动深色开关：保留老用户原来的明暗观感。
            themeMode = defaults.bool(forKey: PrefsKeys.darkTheme) ? .dark : .light
        } else {
            themeMode = .system
        }
        if defaults.object(forKey: PrefsKeys.renameOnSave) != nil {
            renameOnSave = defaults.bool(forKey: PrefsKeys.renameOnSave)
        } else {
            renameOnSave = true
        }
        if defaults.object(forKey: PrefsKeys.feedShowShelf) != nil {
            feedShowShelf = defaults.bool(forKey: PrefsKeys.feedShowShelf)
        }
        if defaults.object(forKey: PrefsKeys.feedShowUsers) != nil {
            feedShowUsers = defaults.bool(forKey: PrefsKeys.feedShowUsers)
        }
        if defaults.object(forKey: PrefsKeys.feedShowNew) != nil {
            feedShowNew = defaults.bool(forKey: PrefsKeys.feedShowNew)
        }
        feedColumns = min(max(defaults.object(forKey: PrefsKeys.feedColumns) == nil ? 1 : defaults.integer(forKey: PrefsKeys.feedColumns), 1), 4)
        if defaults.object(forKey: PrefsKeys.saveByType) != nil {
            saveByType = defaults.bool(forKey: PrefsKeys.saveByType)
        } else {
            saveByType = true
        }
    }

    func updateMasterImage(_ value: Bool) {
        masterImage = value
        defaults.set(value, forKey: PrefsKeys.masterImage)
    }

    func updateHaptic(_ value: Bool) {
        haptic = value
        defaults.set(value, forKey: PrefsKeys.haptic)
    }

    func updateAutoUpdateCheck(_ value: Bool) {
        autoUpdateCheck = value
        defaults.set(value, forKey: PrefsKeys.autoUpdateCheck)
    }

    func updateAutoSyncFavorites(_ value: Bool) {
        autoSyncFavorites = value
        defaults.set(value, forKey: PrefsKeys.autoSyncFavorites)
    }

    func updateStartTab(_ value: HomeTab) {
        startTab = value
        defaults.set(value.rawValue, forKey: PrefsKeys.startTab)
    }

    func markGuideState(_ state: GuideState) {
        defaults.set(state.rawValue, forKey: PrefsKeys.guideState)
    }

    func updateGridColumns(_ value: Int) {
        gridColumns = min(max(value, 1), 5)
        defaults.set(gridColumns, forKey: PrefsKeys.gridColumns)
    }

    func updateGridRowScale(_ value: Int) {
        gridRowScale = min(max(value, 0), 2)
        defaults.set(gridRowScale, forKey: PrefsKeys.gridRowScale)
    }

    func updateThemeMode(_ value: ThemeMode) {
        themeMode = value
        defaults.set(value.rawValue, forKey: PrefsKeys.themeMode)
        defaults.set(value == .dark, forKey: PrefsKeys.darkTheme)
    }

    func updateDarkTheme(_ value: Bool) {
        updateThemeMode(value ? .dark : .light)
    }

    /// 结合系统外观解析当前是否使用深色（`system` 时跟随系统）。
    func resolvedDark(system: ColorScheme) -> Bool {
        switch themeMode {
        case .system: return system == .dark
        case .light: return false
        case .dark: return true
        }
    }

    func updateFeedShowShelf(_ value: Bool) {
        feedShowShelf = value
        defaults.set(value, forKey: PrefsKeys.feedShowShelf)
    }

    func updateFeedShowUsers(_ value: Bool) {
        feedShowUsers = value
        defaults.set(value, forKey: PrefsKeys.feedShowUsers)
    }

    func updateFeedShowNew(_ value: Bool) {
        feedShowNew = value
        defaults.set(value, forKey: PrefsKeys.feedShowNew)
    }

    func updateFeedColumns(_ value: Int) {
        feedColumns = min(max(value, 1), 4)
        defaults.set(feedColumns, forKey: PrefsKeys.feedColumns)
    }

    func updateReadMode(_ value: Int) {
        readMode = min(max(value, 0), 1)
        defaults.set(readMode, forKey: PrefsKeys.readMode)
    }

    func updatePopularSearch(_ value: Bool) {
        popularSearch = value
        defaults.set(value, forKey: PrefsKeys.popularSearch)
    }

    func updateSearchSort(_ value: Int) {
        searchSort = min(max(value, 0), 2)
        defaults.set(searchSort, forKey: PrefsKeys.searchSort)
    }

    func updateSearchPeriod(_ value: Int) {
        searchPeriod = min(max(value, 0), 3)
        defaults.set(searchPeriod, forKey: PrefsKeys.searchPeriod)
    }

    func updateMinBookmarks(_ value: Int) {
        minBookmarks = max(value, 0)
        defaults.set(minBookmarks, forKey: PrefsKeys.minBookmarks)
    }

    func updateMinViews(_ value: Int) {
        minViews = max(value, 0)
        defaults.set(minViews, forKey: PrefsKeys.minViews)
    }

    func updateR18Enabled(_ value: Bool) {
        r18Enabled = value
        if !value {
            r18gEnabled = false
            onlyR18 = false
            defaults.set(false, forKey: PrefsKeys.onlyR18)
        }
        defaults.set(r18Enabled, forKey: PrefsKeys.r18Enabled)
        defaults.set(r18gEnabled, forKey: PrefsKeys.r18gEnabled)
    }

    func updateR18GEnabled(_ value: Bool) {
        r18gEnabled = value
        if value { r18Enabled = true }
        defaults.set(r18Enabled, forKey: PrefsKeys.r18Enabled)
        defaults.set(r18gEnabled, forKey: PrefsKeys.r18gEnabled)
    }

    func updateOnlyR18(_ value: Bool) {
        onlyR18 = value
        if value {
            r18Enabled = true
            defaults.set(true, forKey: PrefsKeys.r18Enabled)
        }
        defaults.set(value, forKey: PrefsKeys.onlyR18)
    }

    func updateDetailCommentsCollapsed(_ value: Bool) {
        detailCommentsCollapsed = value
        defaults.set(value, forKey: PrefsKeys.detailCommentsCollapsed)
    }

    func updateShowAi(_ value: Bool) {
        showAi = value
        defaults.set(value, forKey: PrefsKeys.showAi)
    }

    func updateRenameOnSave(_ value: Bool) {
        renameOnSave = value
        defaults.set(value, forKey: PrefsKeys.renameOnSave)
    }

    func updateSaveByType(_ value: Bool) {
        saveByType = value
        defaults.set(value, forKey: PrefsKeys.saveByType)
    }
}
