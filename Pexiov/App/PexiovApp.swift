import SwiftUI
import PexiovCore

@main
@MainActor
struct PexiovApp: App {
    init() {
        _ = LanguageSettings.shared
        _ = FeatureLogRecorder.shared
        AppNotifier.setup()
        BackgroundRefreshManager.shared.register()
        BackgroundRefreshManager.shared.scheduleNextIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

/// 根视图：系统深浅色 → 语板；GeometryReader 取安全区与宽屏判定注入环境；
/// NavigationStack 承载二级页面栈（路由在 AppRouter）。
@MainActor
struct RootView: View {
    @StateObject private var router = AppRouter.shared
    @Namespace private var zoomNamespace
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var systemColorScheme
    @State private var didApplyLaunchRoute = false
    @State private var didCheckAutoUpdate = false
    @State private var didEvaluateGuide = false
    @State private var showOnboarding = false
    @State private var updateRelease: UpdateChecker.Release?
    @State private var showUpdateAlert = false

    var body: some View {
        GeometryReader { geo in
            let metrics = PexiovMetrics(
                safeTop: geo.safeAreaInsets.top,
                safeBottom: geo.safeAreaInsets.bottom,
                width: geo.size.width,
                height: geo.size.height,
                leadingInset: 0,
                isWide: geo.size.width >= 600,
                isPortrait: geo.size.height >= geo.size.width
            )
            let isDark = settings.resolvedDark(system: systemColorScheme)
            let palette = PexiovPalette.resolve(isDark: isDark)
            NavigationStack(path: $router.path) {
                MainContainer()
                    .navigationDestination(for: Page.self) { page in
                        destination(for: page)
                    }
                    .toolbar(.hidden, for: .navigationBar)
            }
            .environment(\.pexMetrics, metrics)
            .environment(\.pexiovColors, palette)
            .environment(\.pexiovIsDark, isDark)
            .environment(\.locale, LanguageSettings.shared.resolvedLocale)
            .environmentObject(router)
            .environment(\.openURL, OpenURLAction { url in
                let scheme = url.scheme?.lowercased() ?? ""
                guard scheme == "http" || scheme == "https" else { return .systemAction }
                router.openLink(url)
                return .handled
            })
            .environment(\.pexiovTransitionNamespace, zoomNamespace)
            .tint(palette.primary)
            .preferredColorScheme(settings.themeMode.colorScheme)
            .background { palette.pageBackground.ignoresSafeArea() }
            .overlay { BookmarkEditorHost() }
            .onChange(of: "\(auth.isLoggedIn)-\(auth.userId)") { _, _ in
                FavoritesStore.shared.resetAccount()
                NovelFavoritesStore.shared.resetAccount()
                FavoritesStore.shared.syncLocalStarsIfNeeded()
                Task { await PixivWebSession.shared.refreshState() }
            }
            .task {
                evaluateGuideIfNeeded()
                Task { await PixivWebSession.shared.refreshState() }
                #if DEBUG
                await applyLaunchRouteIfNeeded()
                #endif
                FavoritesStore.shared.syncLocalStarsIfNeeded()
                await checkAutoUpdateIfNeeded()
            }
            .fullScreenCover(isPresented: $showOnboarding) {
                OnboardingScreen(
                    onFinish: { showOnboarding = false },
                    onExit: {
                        SettingsStore.shared.markGuideState(.complete)
                        showOnboarding = false
                    }
                )
            }
            .onChange(of: scenePhase) { oldPhase, newPhase in
                // 从后台回到前台时再检查一次更新（对应原版「打开应用或从后台返回时」）。
                if newPhase == .active, oldPhase == .background {
                    FeatureLogRecorder.shared.record("应用回到前台")
                    Task { await checkAutoUpdateIfNeeded(force: true) }
                } else if newPhase == .background {
                    FeatureLogRecorder.shared.record("应用进入后台")
                }
            }
            .alert(
                updateRelease.map { L10n.commonNewVersionVAvailable(String(describing: $0.version)) } ?? L10n.commonUpdateAvailable,
                isPresented: $showUpdateAlert
            ) {
                Button(L10n.commonDownload2) {
                    if let urlString = updateRelease?.url, let url = URL(string: urlString) {
                        openURL(url)
                    }
                }
                Button(L10n.commonLater, role: .cancel) {}
            } message: {
                Text(updateRelease?.notes.isEmpty == false
                     ? String((updateRelease?.notes ?? "").prefix(200))
                     : L10n.commonNewVersionAvailable)
            }
        }
    }

    private func evaluateGuideIfNeeded() {
        guard !didEvaluateGuide else { return }
        didEvaluateGuide = true
        let defaults = UserDefaults.standard
        let stored = defaults.string(forKey: PrefsKeys.guideState)
        let hasFavoritesFile = FavoritesSnapshotStore(directory: FavoritesSnapshotStore.defaultDirectory).fileExists(.device)
        let hasPrior = hasFavoritesFile
            || !FavoritesStore.shared.device.isEmpty
            || !FavoritesStore.shared.copies.isEmpty
            || !FavoritesStore.shared.privateCopies.isEmpty
            || defaults.object(forKey: PrefsKeys.historyEntries) != nil
            || defaults.object(forKey: PrefsKeys.gridColumns) != nil
            || !(defaults.string(forKey: PrefsKeys.userName) ?? "").isEmpty
        let state = GuideState.resolve(stored: stored, hasPriorData: hasPrior)
        switch state {
        case .complete:
            break
        case .existing:
            SettingsStore.shared.markGuideState(.existing)
        case .pending:
            showOnboarding = true
        }
    }

    private func checkAutoUpdateIfNeeded(force: Bool = false) async {
        guard SettingsStore.shared.autoUpdateCheck else { return }
        if !force {
            guard !didCheckAutoUpdate else { return }
            didCheckAutoUpdate = true
        }
        guard !showUpdateAlert else { return }
        guard let release = try? await UpdateChecker.latest() else { return }
        updateRelease = release
        showUpdateAlert = true
    }

    /// 仅 DEBUG：UI 验收可通过启动参数直达页面（`-pexiovInitialRoute search|about|ai|settings|account|following|login|user:<id>|detail:<id>|novel:<id>|pixivision:<id>`）。
    private func applyLaunchRouteIfNeeded() async {
        #if DEBUG
        if didApplyLaunchRoute { return }
        didApplyLaunchRoute = true
        guard let route = UserDefaults.standard.string(forKey: "pexiovInitialRoute"), !route.isEmpty else { return }
        let parts = route.split(separator: ":", maxSplits: 1).map(String.init)
        let name = parts.first ?? route
        let arg = parts.count > 1 ? parts[1] : ""
        switch name {
        case "search":
            if let query = UserDefaults.standard.string(forKey: "pexiovInitialQuery"), !query.isEmpty {
                SearchSession.shared.pendingQuery = query
            }
            router.push(.search)
        case "about":
            router.push(.about)
        case "ai":
            router.push(.aiSettings)
        case "settings":
            router.push(.settings)
        case "account":
            router.push(.account)
        case "following":
            router.push(.following)
        case "login":
            router.push(.login)
        case "user":
            if let id = Int64(arg) { router.push(.user(id)) }
        case "detail":
            if let id = Int64(arg), let illust = await PixivRepository.shared.illustDetail(id: id) {
                router.pushDetail(illust)
            }
        case "novel":
            if let id = Int64(arg), let novel = await PixivRepository.shared.novelDetail(id: id) {
                router.push(.novel(novel))
            }
        case "pixivision":
            if let id = Int64(arg) {
                let lang = PixivisionService.langCode()
                let items = await PixivisionService.shared.list(limit: 30)
                if let item = items.first(where: { $0.id == id }) {
                    router.push(.pixivision(item))
                } else {
                    router.push(.pixivision(PixivisionItem(
                        id: id,
                        title: "",
                        category: "",
                        coverUrl: "https://embed.pixiv.net/pixivision/\(lang)/a/\(id)/ogimage.jpg",
                        url: "https://www.pixivision.net/\(lang)/a/\(id)"
                    )))
                }
            }
        case "reader":
            if let id = Int64(arg), let novel = await PixivRepository.shared.novelDetail(id: id) {
                router.push(.novelReader(novel))
            }
        case "webbrowser":
            if let url = URL(string: arg) {
                router.openLink(url)
            }
        case "viewer":
            if let id = Int64(arg), let illust = await PixivRepository.shared.illustDetail(id: id) {
                let spec = ViewerSpec(
                    urls: illust.pageUrls,
                    startIndex: 0,
                    aspectRatio: illust.height > 0 ? CGFloat(illust.width) / CGFloat(illust.height) : 0,
                    thumbs: illust.pageUrls.indices.map { illust.pageUrl($0, thumb: true) },
                    illustId: illust.id,
                    isManga: illust.isManga || (!illust.isUgoira && MangaTags.anyManga(illust.tags))
                )
                router.push(.viewer(spec))
            }
        case "fanbox":
            router.push(.fanboxHome)
        case "fanboxsearch":
            router.push(.fanboxSearch(arg))
        case "fanboxcreator":
            if !arg.isEmpty { router.push(.fanboxCreator(arg)) }
        case "fanboxtag":
            if !arg.isEmpty { router.push(.fanboxTag(arg)) }
        case "fanboxpost":
            if !arg.isEmpty { router.push(.fanboxPost(arg, "")) }
        case "fanboxfollowing":
            router.push(.fanboxFollowing)
        default:
            break
        }
        #endif
    }

    @ViewBuilder
    private func destination(for page: Page) -> some View {
        Group {
            switch page {
            case .detail(let route):
                DetailScreen(
                    illust: route.illust,
                    zoomSourceID: route.zoomSourceID,
                    recordHistory: route.recordHistory
                )
            case .viewer(let spec):
                ImageViewerScreen(
                    urls: spec.urls,
                    startIndex: spec.startIndex,
                    aspectRatio: spec.aspectRatio,
                    thumbs: spec.thumbs,
                    illustId: spec.illustId,
                    zoomSourceID: spec.zoomSourceID,
                    isManga: spec.isManga,
                    autoTranslate: spec.autoTranslate
                )
            case .aiSettings:
                AiScreen()
            case .mutes:
                MuteScreen()
            case .history:
                HistoryScreen()
            case .series(let ref):
                SeriesScreen(
                    ref: ref,
                    onBack: { router.pop() },
                    onOpenDetail: { router.pushDetail($0) },
                    onOpenNovel: { router.push(.novel($0)) }
                )
            case .seriesShelf:
                SeriesShelfScreen(
                    onBack: { router.pop() },
                    onOpenSeries: { router.push(.series($0)) }
                )
            case .pixivision(let item):
                PixivisionDetailScreen(item: item)
            case .collections:
                CollectionsScreen()
            case .collection(let item):
                CollectionDetailScreen(item: item)
            case .following:
                FollowingScreen()
            case .account:
                AccountScreen()
            case .tokenExport:
                TokenScreen(export: true)
            case .tokenLogin:
                TokenScreen(export: false)
            case .downloads:
                DownloadsScreen()
            case .notify:
                NotifyScreen()
            case .settings:
                SettingsPageScreen()
            case .onboarding:
                OnboardingScreen(
                    onFinish: { router.pop() },
                    onExit: { router.pop() }
                )
            case .user(let userId):
                UserScreen(userId: userId)
            case .novel(let novel):
                NovelScreen(novel: novel)
            case .novelReader(let novel):
                NovelReaderScreen(novel: novel)
            case .login:
                LoginScreen()
            case .about:
                AboutScreen()
            case .search:
                SearchScreen()
            case .webBrowser(let url):
                WebBrowserScreen(url: url)
            case .featureLog:
                FeatureLogScreen()
            case .comments(let route):
                CommentsScreen(route: route)
            case .fanboxHome:
                FanboxHomeScreen()
            case .fanboxSearch(let query):
                FanboxSearchScreen(initialQuery: query)
            case .fanboxCreator(let creatorId):
                FanboxCreatorScreen(creatorId: creatorId)
            case .fanboxTag(let tag):
                FanboxTagScreen(tag: tag)
            case .fanboxPost(let postId, let title):
                FanboxPostScreen(postId: postId, initialTitle: title)
            case .fanboxFollowing:
                FanboxFollowingScreen()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
