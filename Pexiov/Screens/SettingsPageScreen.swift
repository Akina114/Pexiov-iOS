import SwiftUI
import PexiovCore

/// 设置二级页（对应原版 `ui/screens/SettingsPage.kt`）：外观 / 数据 / AI。
@MainActor
struct SettingsPageScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @Environment(\.openURL) private var openURL
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var ai = AiSettings.shared
    @State private var scrollOffset: CGFloat = 0
    @State private var confirmClearCache = false
    @State private var cacheStats: CacheStats?
    @State private var accountSyncResult: Bool?

    private struct CacheStats {
        let translationCount: Int
        let translationBytes: Int64
        let mangaCount: Int
        let mangaBytes: Int64
        let imageBytes: Int64
    }

    private var columnOptions: [(Int, String)] {
        [(1, I18n.t("单列大卡")), (2, I18n.t("两列")), (3, I18n.t("三列")), (4, I18n.t("四列")), (5, I18n.t("五列"))]
    }

    private var rowOptions: [(Int, String)] {
        [(0, I18n.t("紧凑")), (1, I18n.t("标准")), (2, I18n.t("宽松"))]
    }

    private var cacheSummary: String {
        guard let stats = cacheStats else { return I18n.t("统计中…") }
        return I18n.f(
            "译文 {0} 篇 {1} · 漫画 {2} 页 {3} · 图片缓存 {4}",
            String(stats.translationCount), formatBytes(stats.translationBytes),
            String(stats.mangaCount), formatBytes(stats.mangaBytes),
            formatBytes(stats.imageBytes)
        )
    }

    private var languageSummary: String {
        LanguageSettings.shared.language == .system
            ? I18n.t("跟随系统")
            : LanguageSettings.shared.language.nativeLabel
    }

    private func languageLabel(_ language: AppLanguage) -> String {
        language == .system ? I18n.t("跟随系统") : language.nativeLabel
    }

    private var columnsLabel: String {
        columnOptions.first(where: { $0.0 == settings.gridColumns })?.1 ?? I18n.t("两列")
    }

    private var rowScaleLabel: String {
        switch settings.gridRowScale {
        case 0: return I18n.t("紧凑")
        case 2: return I18n.t("宽松")
        default: return I18n.t("标准")
        }
    }

    private var accountSyncNote: String? {
        guard let ok = accountSyncResult else { return nil }
        return ok
            ? I18n.t("AI 作品设置已同步到 pixiv 账号")
            : I18n.t("AI 作品设置同步到 pixiv 账号失败（本地已生效）")
    }

    private var aiSummary: String {
        if !ai.enabled { return I18n.f("未启用 · {0}", String(describing: ai.engineLabel)) }
        if !ai.isReady { return I18n.f("{0} · 配置未完成", String(describing: ai.engineLabel)) }
        return "\(ai.engineLabel) · \(ai.model)"
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    ScrollOffsetReporter()
                    appearanceGroup
                    dataGroup
                    if let note = accountSyncNote {
                        Text(note)
                            .font(.system(size: 11))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .padding(.horizontal, 4)
                    }
                    externalLinksGroup
                    aiGroup
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: I18n.t("设置"),
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)

            if confirmClearCache {
                OverlayDialog(title: I18n.t("清理缓存？"), summary: I18n.t("会删掉译文缓存与图片缓存，译文需要重新翻译")) {
                    HStack(spacing: 12) {
                        FlatTextButton(text: I18n.t("取消"), fullWidth: true) {
                            confirmClearCache = false
                        }
                        FlatTextButton(text: I18n.t("清理"), primary: true, fullWidth: true) {
                            confirmClearCache = false
                            clearCache()
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: confirmClearCache)
        .task {
            await refreshCacheStats()
        }
    }

    @ViewBuilder
    private var appearanceGroup: some View {
        SettingsGroup(title: I18n.t("外观")) {
            SwitchRow(
                title: I18n.t("深色主题"),
                summary: I18n.t("手动切换深色 / 浅色外观"),
                isOn: Binding(
                    get: { settings.darkTheme },
                    set: { settings.updateDarkTheme($0) }
                )
            )
            .preferenceClip(.first)

            MenuRow(title: I18n.t("语言"), summary: languageSummary) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Button {
                        LanguageSettings.shared.setLanguage(language)
                    } label: {
                        if language == LanguageSettings.shared.language {
                            Label(languageLabel(language), systemImage: "checkmark")
                        } else {
                            Text(languageLabel(language))
                        }
                    }
                }
            }
            .preferenceClip(.middle)

            MenuRow(title: I18n.t("默认启动页"), summary: I18n.t("下次启动时生效喵"), valueText: settings.startTab.label) {
                ForEach(HomeTab.allCases, id: \.self) { tab in
                    Button {
                        settings.updateStartTab(tab)
                    } label: {
                        if tab == settings.startTab {
                            Label(tab.label, systemImage: "checkmark")
                        } else {
                            Text(tab.label)
                        }
                    }
                }
            }
            .preferenceClip(.middle)

            ArrowRow(title: I18n.t("使用引导"), summary: I18n.t("重选启动页，顺便练练收藏手势喵")) {
                router.push(.onboarding)
            }
            .preferenceClip(.middle)

            SwitchRow(
                title: I18n.t("触感反馈"),
                summary: I18n.t("拖动底栏、按卡片的时候轻轻震一下喵"),
                isOn: Binding(
                    get: { settings.haptic },
                    set: { settings.updateHaptic($0) }
                )
            )
            .preferenceClip(.middle)

            MenuRow(title: I18n.t("排列列数"), summary: columnsLabel) {
                ForEach(Array(columnOptions.enumerated()), id: \.offset) { _, option in
                    Button {
                        settings.updateGridColumns(option.0)
                    } label: {
                        if settings.gridColumns == option.0 {
                            Label(option.1, systemImage: "checkmark")
                        } else {
                            Text(option.1)
                        }
                    }
                }
            }
            .preferenceClip(.middle)

            MenuRow(title: I18n.t("排列行高"), summary: rowScaleLabel) {
                ForEach(Array(rowOptions.enumerated()), id: \.offset) { _, option in
                    Button {
                        settings.updateGridRowScale(option.0)
                    } label: {
                        if settings.gridRowScale == option.0 {
                            Label(option.1, systemImage: "checkmark")
                        } else {
                            Text(option.1)
                        }
                    }
                }
            }
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var dataGroup: some View {
        SettingsGroup(title: I18n.t("数据")) {
            SwitchRow(
                title: I18n.t("打开应用时检查更新"),
                summary: I18n.t("有新版再提醒；运行更新在后台通知里管理喵"),
                isOn: Binding(
                    get: { settings.autoUpdateCheck },
                    set: { settings.updateAutoUpdateCheck($0) }
                )
            )
            .preferenceClip(.first)

            SwitchRow(
                title: I18n.t("加载大图"),
                summary: I18n.t("列表用 1200px 的长边大图，关掉就退回 540px 小图喵～"),
                isOn: Binding(
                    get: { settings.masterImage },
                    set: { settings.updateMasterImage($0) }
                )
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: I18n.t("保存时用标题命名"),
                summary: I18n.t("存成 画师 - 标题 - id_p页，关掉只剩 pixiv_id_p页 哦"),
                isOn: Binding(
                    get: { settings.renameOnSave },
                    set: { settings.updateRenameOnSave($0) }
                )
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: I18n.t("按类型分文件夹"),
                summary: I18n.t("下载到应用时按 插画 / 漫画 / 动图 分目录保存"),
                isOn: Binding(
                    get: { settings.saveByType },
                    set: { settings.updateSaveByType($0) }
                )
            )
            .preferenceClip(.middle)

            ArrowRow(title: I18n.t("通知管理"), summary: I18n.t("关注新作、追更、特辑和下载提醒都在这喵")) {
                router.push(.notify)
            }
            .preferenceClip(.middle)

            SwitchRow(
                title: I18n.t("R-18 作品"),
                summary: auth.isLoggedIn ? I18n.t("允许显示 R-18 内容和 R-18 排行喵") : I18n.t("先登录才有得看喵"),
                isOn: Binding(
                    get: { settings.r18Enabled },
                    set: { settings.updateR18Enabled($0) }
                ),
                enabled: auth.isLoggedIn
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: I18n.t("R-18G 作品"),
                summary: auth.isLoggedIn ? I18n.t("比 R-18 更重一档，打开会顺手把 R-18 也开上喵") : I18n.t("先登录才有得看喵"),
                isOn: Binding(
                    get: { settings.r18gEnabled },
                    set: { settings.updateR18GEnabled($0) }
                ),
                enabled: auth.isLoggedIn && settings.r18Enabled
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: I18n.t("AI 作品"),
                summary: I18n.t("关掉就把 AI 生成的家伙筛掉；登录时会同步到 pixiv 账号"),
                isOn: Binding(
                    get: { settings.showAi },
                    set: { value in
                        settings.updateShowAi(value)
                        guard auth.isLoggedIn else { return }
                        Task {
                            let result = await AccountSettingsService.shared.setShowAi(value)
                            switch result {
                            case .success:
                                accountSyncResult = true
                            case .failure:
                                accountSyncResult = false
                            }
                        }
                    }
                )
            )
            .preferenceClip(.middle)

            ArrowRow(
                title: I18n.t("pixiv 网页版浏览设置"),
                summary: I18n.t("这两个开关只认网页端喵，点了会带你去改")
            ) {
                if let url = URL(string: "https://www.pixiv.net/settings/viewing") {
                    openURL(url)
                }
            }
            .preferenceClip(.middle)

            BasicRow(title: I18n.t("排行来源"), summary: I18n.t("pixiv.net 的 ranking.php 呀"))
                .preferenceClip(.middle)

            ArrowRow(title: I18n.t("清理缓存"), summary: cacheSummary) {
                confirmClearCache = true
            }
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var externalLinksGroup: some View {
        SettingsGroup(title: I18n.t("外部链接与跳转")) {
            SwitchRow(
                title: I18n.t("响应外部 pixiv 链接"),
                summary: I18n.t("从其它应用打开 pexiov:// 或 pixiv:// 链接时在应用内跳转喵"),
                isOn: Binding(
                    get: { settings.linkHandleExternal },
                    set: { settings.updateLinkHandleExternal($0) }
                )
            )
            .preferenceClip(.first)

            BasicRow(
                title: I18n.t("划词菜单显示「用 Pexiov 打开」"),
                summary: I18n.t("iOS 需要分享扩展，当前版本暂未提供")
            )
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var aiGroup: some View {
        SettingsGroup(title: "AI") {
            ArrowRow(title: I18n.t("AI 翻译"), summary: aiSummary) {
                router.push(.aiSettings)
            }
            .preferenceClip(.single)
        }
    }

    private func refreshCacheStats() async {
        let translation = AiTranslationCache.stats()
        let manga = MangaTranslationCache.stats()
        let images = await ImageLoader.shared.diskCacheSize()
        cacheStats = CacheStats(
            translationCount: translation.count,
            translationBytes: translation.bytes,
            mangaCount: manga.count,
            mangaBytes: manga.bytes,
            imageBytes: images
        )
    }

    private func clearCache() {
        AiTranslationCache.clearAll()
        MangaTranslationCache.clearAll()
        Task {
            await ImageLoader.shared.clearDisk()
            await refreshCacheStats()
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        if bytes >= 1024 * 1024 * 1024 {
            return String(format: "%.1f GB", Double(bytes) / 1024 / 1024 / 1024)
        }
        if bytes >= 1024 * 1024 {
            return String(format: "%.1f MB", Double(bytes) / 1024 / 1024)
        }
        if bytes >= 1024 {
            return "\(bytes / 1024) KB"
        }
        return "\(bytes) B"
    }
}
