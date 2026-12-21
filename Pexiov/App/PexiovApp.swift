import SwiftUI
import PexiovCore

@main
@MainActor
struct PexiovApp: App {
    init() {
        _ = LanguageSettings.shared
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
            let isDark = settings.darkTheme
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
            .environment(\.pexiovTransitionNamespace, zoomNamespace)
            .tint(palette.primary)
            .preferredColorScheme(isDark ? .dark : .light)
            .background { palette.pageBackground.ignoresSafeArea() }
            .overlay { BookmarkEditorHost() }
            .onChange(of: auth.isLoggedIn) { _, _ in FavoritesStore.shared.resetAccount() }
            .onChange(of: auth.userId) { _, _ in FavoritesStore.shared.resetAccount() }
            .task {
                evaluateGuideIfNeeded()
                #if DEBUG
                await applyLaunchRouteIfNeeded()
                #endif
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
            .onOpenURL { url in
                handleExternalLink(url)
            }
            .onChange(of: scenePhase) { oldPhase, newPhase in
                // 从后台回到前台时再检查一次更新（对应原版「打开应用或从后台返回时」）。
                if newPhase == .active, oldPhase == .background {
                    Task { await checkAutoUpdateIfNeeded(force: true) }
                }
            }
            .alert(
                updateRelease.map { I18n.f("发现新版本 v{0}", String(describing: $0.version)) } ?? I18n.t("发现新版本"),
                isPresented: $showUpdateAlert
            ) {
                Button(I18n.t("去下载")) {
                    if let urlString = updateRelease?.url, let url = URL(string: urlString) {
                        openURL(url)
                    }
                }
                Button(I18n.t("稍后"), role: .cancel) {}
            } message: {
                Text(updateRelease?.notes.isEmpty == false
                     ? String((updateRelease?.notes ?? "").prefix(200))
                     : I18n.t("有新版本可用"))
            }
        }
    }

    private func handleExternalLink(_ url: URL) {
        guard SettingsStore.shared.linkHandleExternal else { return }
        let scheme = (url.scheme ?? "").lowercased()
        if scheme == "pexiov" || scheme == "pixiv" {
            let host = (url.host ?? "").lowercased()
            if host == "series" {
                if let ref = seriesRefFromLink("pexiov://series\(url.path)") {
                    router.push(.series(ref))
                }
                return
            }
            let mapped = "https://www.pixiv.net/\(host)\(url.path)"
            guard let target = URL(string: mapped) else { return }
            routePixivLink(target)
            return
        }
        if scheme == "https" || scheme == "http" {
            routePixivLink(url)
        }
    }

    private func routePixivLink(_ url: URL) {
        switch PixivLink.parse(url.absoluteString) {
        case .artwork(let id):
            Task {
                if let illust = await PixivRepository.shared.illustDetail(id: id) {
                    router.pushDetail(illust)
                }
            }
        case .user(let id):
            router.push(.user(id))
        case .tag(let name):
            SearchSession.shared.pendingQuery = "#\(name)"
            SearchSession.shared.searchType = 0
            SettingsStore.shared.updateSearchSort(0)
            router.push(.search)
        case .pixivision(let id):
            Task {
                let list = await PixivisionService.shared.list(limit: 20)
                if let item = list.first(where: { $0.id == id }) {
                    router.push(.pixivision(item))
                } else {
                    router.push(.pixivision(PixivisionItem(
                        id: id,
                        title: "Pixivision #\(id)",
                        category: "",
                        coverUrl: "",
                        url: "https://www.pixivision.net/zh/a/\(id)"
                    )))
                }
            }
        case .me, .unknown:
            break
        }
    }

    private func evaluateGuideIfNeeded() {
        guard !didEvaluateGuide else { return }
        didEvaluateGuide = true
        let defaults = UserDefaults.standard
        let stored = defaults.string(forKey: PrefsKeys.guideState)
        let hasPrior = defaults.object(forKey: PrefsKeys.favoritesItems) != nil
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

    /// 仅 DEBUG：UI 验收可通过启动参数直达页面（`-pexiovInitialRoute search|about|ai|settings|login|user:<id>|detail:<id>|novel:<id>`）。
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
                    zoomSourceID: spec.zoomSourceID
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
            case .login:
                LoginScreen()
            case .about:
                AboutScreen()
            case .search:
                SearchScreen()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
