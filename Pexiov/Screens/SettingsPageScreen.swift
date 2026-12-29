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
    @State private var accountSyncMessage: String?
    @State private var viewingRestrictGeneration: UInt64 = 0
    @State private var viewingRestrictChain: Task<Void, Never>?
    @State private var aiSyncGeneration: UInt64 = 0
    @State private var aiSyncChain: Task<Void, Never>?

    private struct CacheStats {
        let translationCount: Int
        let translationBytes: Int64
        let mangaCount: Int
        let mangaBytes: Int64
        let imageBytes: Int64
    }

    private var columnOptions: [(Int, String)] {
        [(1, L10n.onboardingSingleColumn), (2, L10n.onboardingN2Columns), (3, L10n.onboardingN3Columns), (4, L10n.onboardingN4Columns), (5, L10n.onboardingN5Columns)]
    }

    private var rowOptions: [(Int, String)] {
        [(0, L10n.settingsCompact), (1, L10n.novelStandard), (2, L10n.settingsRelaxed)]
    }

    private var cacheSummary: String {
        guard let stats = cacheStats else { return L10n.settingsCalculating }
        return L10n.settingsTranslationsMangaPagesImageCache(String(stats.translationCount), formatBytes(stats.translationBytes),
            String(stats.mangaCount), formatBytes(stats.mangaBytes),
            formatBytes(stats.imageBytes)
        )
    }

    private var languageSummary: String {
        LanguageSettings.shared.language == .system
            ? L10n.commonFollowSystem
            : LanguageSettings.shared.language.nativeLabel
    }

    private func languageLabel(_ language: AppLanguage) -> String {
        language == .system ? L10n.commonFollowSystem : language.nativeLabel
    }

    private var columnsLabel: String {
        columnOptions.first(where: { $0.0 == settings.gridColumns })?.1 ?? L10n.onboardingN2Columns
    }

    private var rowScaleLabel: String {
        switch settings.gridRowScale {
        case 0: return L10n.settingsCompact
        case 2: return L10n.settingsRelaxed
        default: return L10n.novelStandard
        }
    }


    private var aiSummary: String {
        if !ai.enabled { return L10n.settingsDisabled(String(describing: ai.engineLabel)) }
        if !ai.isReady { return L10n.settingsSetupIncomplete(String(describing: ai.engineLabel)) }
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
                    if let note = accountSyncMessage {
                        Text(note)
                            .font(.system(size: 11))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .padding(.horizontal, 4)
                    }
                    aiGroup
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.commonSettings,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)

            if confirmClearCache {
                OverlayDialog(title: L10n.settingsClearCache2, summary: L10n.settingsThisRemovesTranslationAndImage) {
                    HStack(spacing: 12) {
                        FlatTextButton(text: L10n.commonCancel, fullWidth: true) {
                            confirmClearCache = false
                        }
                        FlatTextButton(text: L10n.settingsClear, primary: true, fullWidth: true) {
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
        SettingsGroup(title: L10n.settingsAppearance) {
            MenuRow(title: L10n.onboardingThemeMode, summary: settings.themeMode.label) {
                ForEach(ThemeMode.allCases) { mode in
                    Button {
                        settings.updateThemeMode(mode)
                    } label: {
                        if mode == settings.themeMode {
                            Label(mode.label, systemImage: "checkmark")
                        } else {
                            Text(mode.label)
                        }
                    }
                }
            }
            .preferenceClip(.first)

            MenuRow(title: L10n.onboardingLanguage, summary: languageSummary) {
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

            MenuRow(title: L10n.onboardingStartPage, summary: L10n.settingsAppliesOnNextLaunch, valueText: settings.startTab.label) {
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

            ArrowRow(title: L10n.settingsSetupGuide, summary: L10n.settingsChooseAStartPageAnd) {
                router.push(.onboarding)
            }
            .preferenceClip(.middle)

            SwitchRow(
                title: L10n.onboardingHaptics,
                summary: L10n.onboardingLightHapticFeedbackWhenDragging,
                isOn: Binding(
                    get: { settings.haptic },
                    set: { settings.updateHaptic($0) }
                )
            )
            .preferenceClip(.middle)

            MenuRow(title: L10n.onboardingGridColumns, summary: columnsLabel) {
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

            MenuRow(title: L10n.settingsRowHeight, summary: rowScaleLabel) {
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
        SettingsGroup(title: L10n.settingsData) {
            SwitchRow(
                title: L10n.settingsCheckForUpdatesOnLaunch,
                summary: L10n.settingsOnlyNotifyAboutNewVersions,
                isOn: Binding(
                    get: { settings.autoUpdateCheck },
                    set: { settings.updateAutoUpdateCheck($0) }
                )
            )
            .preferenceClip(.first)

            SwitchRow(
                title: L10n.settingsLoadFullSizeImages,
                summary: L10n.settingsUse1200pxLongEdgeImages,
                isOn: Binding(
                    get: { settings.masterImage },
                    set: { settings.updateMasterImage($0) }
                )
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: L10n.settingsNameSavedFilesAfterThe,
                summary: L10n.settingsSavedAsArtistTitleId,
                isOn: Binding(
                    get: { settings.renameOnSave },
                    set: { settings.updateRenameOnSave($0) }
                )
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: L10n.settingsSeparateFoldersByType,
                summary: L10n.settingsSaveDownloadsToTheApp,
                isOn: Binding(
                    get: { settings.saveByType },
                    set: { settings.updateSaveByType($0) }
                )
            )
            .preferenceClip(.middle)

            ArrowRow(title: L10n.notifyNotifications, summary: L10n.settingsFollowedWorksSeriesPixivisionAnd) {
                router.push(.notify)
            }
            .preferenceClip(.middle)

            SwitchRow(
                title: L10n.settingsR18Works,
                summary: auth.isLoggedIn ? L10n.settingsAllowR18ContentAnd : L10n.settingsSignInFirstToView,
                isOn: Binding(
                    get: { settings.r18Enabled },
                    set: { value in
                        settings.updateR18Enabled(value)
                        syncViewingRestrict()
                    }
                ),
                enabled: auth.isLoggedIn
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: L10n.settingsR18gWorks,
                summary: auth.isLoggedIn ? L10n.settingsAStricterTierThanR : L10n.settingsSignInFirstToView,
                isOn: Binding(
                    get: { settings.r18gEnabled },
                    set: { value in
                        settings.updateR18GEnabled(value)
                        syncViewingRestrict()
                    }
                ),
                enabled: auth.isLoggedIn && settings.r18Enabled
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: L10n.searchR18Only,
                summary: auth.isLoggedIn
                    ? L10n.settingsSearchShowsR18Works
                    : L10n.settingsLogInAndCompleteIn,
                isOn: Binding(
                    get: { settings.onlyR18 },
                    set: { value in
                        let wasR18Enabled = settings.r18Enabled
                        settings.updateOnlyR18(value)
                        // 打开「仅显示 R-18」会联动开启 R-18，联动变化时同步账号浏览设置。
                        if settings.r18Enabled != wasR18Enabled {
                            syncViewingRestrict()
                        }
                    }
                ),
                enabled: auth.isLoggedIn
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: L10n.settingsAiWorks,
                summary: L10n.settingsTurnOffToFilterOut,
                isOn: Binding(
                    get: { settings.showAi },
                    set: { value in
                        settings.updateShowAi(value)
                        guard auth.isLoggedIn else { return }
                        aiSyncGeneration &+= 1
                        let generation = aiSyncGeneration
                        let previous = aiSyncChain
                        aiSyncChain = Task { @MainActor in
                            await previous?.value
                            guard generation == aiSyncGeneration else { return }
                            let result = await AccountSettingsService.shared.setShowAi(value)
                            guard generation == aiSyncGeneration else { return }
                            switch result {
                            case .success:
                                accountSyncMessage = L10n.settingsAiWorksSettingSyncedTo
                            case .failure:
                                accountSyncMessage = L10n.settingsCouldnTSyncAiWorks
                            }
                        }
                    }
                )
            )
            .preferenceClip(.middle)

            ArrowRow(
                title: L10n.settingsPixivWebViewingSettings,
                summary: L10n.settingsAccountAgeRestrictionSyncsWith
            ) {
                if let url = URL(string: PixivUrls.viewingSettingsPage) {
                    openURL(url)
                }
            }
            .preferenceClip(.middle)

            SwitchRow(
                title: L10n.settingsCollapseCommentsByDefault,
                summary: L10n.settingsCollapseCommentsFirstOnWork,
                isOn: Binding(
                    get: { settings.detailCommentsCollapsed },
                    set: { settings.updateDetailCommentsCollapsed($0) }
                )
            )
            .preferenceClip(.middle)

            BasicRow(title: L10n.settingsRankingSource, summary: L10n.settingsPixivNetSRankingPhp)
                .preferenceClip(.middle)

            ArrowRow(title: L10n.settingsClearCache, summary: cacheSummary) {
                confirmClearCache = true
            }
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var aiGroup: some View {
        SettingsGroup(title: "AI") {
            ArrowRow(title: L10n.commonAiTranslate, summary: aiSummary) {
                router.push(.aiSettings)
            }
            .preferenceClip(.single)
        }
    }

    private func syncViewingRestrict() {
        guard auth.isLoggedIn else { return }
        viewingRestrictGeneration &+= 1
        let generation = viewingRestrictGeneration
        let level = settings.r18gEnabled ? 2 : (settings.r18Enabled ? 1 : 0)
        let previous = viewingRestrictChain
        viewingRestrictChain = Task { @MainActor in
            await previous?.value
            guard generation == viewingRestrictGeneration else { return }
            let result = await AccountSettingsService.shared.setViewingRestrict(level)
            guard generation == viewingRestrictGeneration else { return }
            switch result {
            case .success:
                accountSyncMessage = L10n.settingsViewingSettingsSyncedToPixiv
            case .failure(let error):
                let message = (error as? PixivWebError)?.message
                accountSyncMessage = message ?? L10n.settingsFailedToSyncViewingSettings
            }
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
