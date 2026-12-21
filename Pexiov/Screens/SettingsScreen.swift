import SwiftUI
import PexiovCore

/// 设置页（对应原版 `SettingsScreen.kt`）：
/// 账号 / 外观（深色主题、触感、列数、行高）/ 数据 / AI / 关于。
@MainActor
struct SettingsScreen: View {
    let onOpenAbout: () -> Void
    let onLogin: () -> Void
    let onOpenAiTranslate: () -> Void
    var onOpenMutes: () -> Void = {}
    var onOpenHistory: () -> Void = {}
    var onOpenSeriesShelf: () -> Void = {}
    var onOpenCollections: () -> Void = {}
    var onOpenFollowing: () -> Void = {}
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var ai = AiSettings.shared
    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var history = HistoryStore.shared
    @ObservedObject private var series = SeriesStore.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @Environment(\.openURL) private var openURL
    @State private var confirmLogout = false
    @StateObject private var toast = ToastPresenter()

    private let columnOptions: [(Int, String)] = [(1, "单列大卡"), (2, "两列"), (3, "三列"), (4, "四列"), (5, "五列")]
    private let rowOptions: [(Int, String)] = [(0, "紧凑"), (1, "标准"), (2, "宽松")]

    private var columnsLabel: String {
        columnOptions.first(where: { $0.0 == settings.gridColumns })?.1 ?? "两列"
    }

    private var rowScaleLabel: String {
        switch settings.gridRowScale {
        case 0: return "紧凑"
        case 2: return "宽松"
        default: return "标准"
        }
    }

    private var aiSummary: String {
        if !ai.enabled { return "未启用" }
        if ai.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "已启用 · 还没填 API Key" }
        return "已启用 · \(ai.model)"
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 8) {
                        accountGroup
                        appearanceGroup
                        dataGroup
                        aiGroup
                        aboutGroup
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, mainTopPadding(metrics))
                    .padding(.bottom, mainBottomPadding(metrics))
                }
            }
            .trackScrollOffset { onScrollOffset($0) }

            if confirmLogout {
                OverlayDialog(title: "退出登录？", summary: "本地星标会保留，账号同步与 R18 排行将不可用") {
                    HStack(spacing: 12) {
                        FlatTextButton(text: "取消", fullWidth: true) {
                            confirmLogout = false
                        }
                        FlatTextButton(text: "退出", primary: true, fullWidth: true) {
                            confirmLogout = false
                            AuthManager.shared.logout()
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: confirmLogout)
        .modifier(ToastOverlay(presenter: toast))
    }

    @ViewBuilder
    private var accountGroup: some View {
        SettingsGroup(title: "账号") {
            if auth.isLoggedIn {
                ArrowRow(
                    title: auth.userName.isEmpty ? "已登录" : auth.userName,
                    summary: "打开 pixiv 账号主页 · R18 已解锁"
                ) {
                    if let url = URL(string: "https://www.pixiv.net/users/\(auth.userId)") {
                        openURL(url)
                    }
                }
                .preferenceClip(.first)

                ArrowRow(title: "同步公开收藏", summary: "拉取账号公开收藏与标签，不混入本地星标") {
                    Task {
                        let result = await favorites.syncPublic()
                        switch result {
                        case .success(let count):
                            toast.show("已同步公开收藏 · \(count)")
                        case .failure:
                            toast.show("同步失败，已保留原有收藏")
                        }
                    }
                }
                .preferenceClip(.middle)

                ArrowRow(title: "关注的作者", summary: "公开 / 匿名关注列表 · 最近作品") {
                    onOpenFollowing()
                }
                .preferenceClip(.middle)

                ArrowRow(title: "退出登录") {
                    confirmLogout = true
                }
                .preferenceClip(.last)
            } else {
                ArrowRow(title: "登录 pixiv", summary: "同步收藏 · 解锁 R18 排行") {
                    onLogin()
                }
                .preferenceClip(.single)
            }
        }
    }

    @ViewBuilder
    private var appearanceGroup: some View {
        SettingsGroup(title: "外观") {
            SwitchRow(
                title: "深色主题",
                summary: "手动切换深色 / 浅色外观",
                isOn: Binding(
                    get: { settings.darkTheme },
                    set: { settings.updateDarkTheme($0) }
                )
            )
            .preferenceClip(.first)

            SwitchRow(
                title: "触感反馈",
                summary: "拖动底栏与按压卡片时振动",
                isOn: Binding(
                    get: { settings.haptic },
                    set: { settings.updateHaptic($0) }
                )
            )
            .preferenceClip(.middle)

            MenuRow(title: "排列列数", summary: columnsLabel) {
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

            MenuRow(title: "排列行高", summary: rowScaleLabel) {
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
        SettingsGroup(title: "数据") {
            SwitchRow(
                title: "加载大图",
                summary: "列表用 1200px 长边图，关掉则用 540px 缩略图",
                isOn: Binding(
                    get: { settings.masterImage },
                    set: { settings.updateMasterImage($0) }
                )
            )
            .preferenceClip(.first)

            SwitchRow(
                title: "R-18 排行",
                summary: auth.isLoggedIn ? "在主页显示 R-18 折叠区" : "登录后可用",
                isOn: Binding(
                    get: { settings.r18Enabled },
                    set: { settings.updateR18Enabled($0) }
                ),
                enabled: auth.isLoggedIn
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: "R-18G",
                summary: auth.isLoggedIn ? "开启后显示 R-18G 内容（会自动开启 R-18）" : "登录后可用",
                isOn: Binding(
                    get: { settings.r18gEnabled },
                    set: { settings.updateR18GEnabled($0) }
                ),
                enabled: auth.isLoggedIn
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: "AI 作品",
                summary: "显示 AI 生成作品，关掉后在列表里过滤",
                isOn: Binding(
                    get: { settings.showAi },
                    set: { settings.updateShowAi($0) }
                )
            )
            .preferenceClip(.middle)

            ArrowRow(
                title: "浏览历史",
                summary: history.entries.isEmpty ? "还没有浏览记录" : "\(history.entries.count) 条记录 · 含小说进度"
            ) {
                onOpenHistory()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: "追更架",
                summary: {
                    let count = series.entries.values.filter { $0.owner == series.currentOwner && $0.followed }.count
                    return count > 0 ? "已追更 \(count) 部系列" : "还没有追更的系列"
                }()
            ) {
                onOpenSeriesShelf()
            }
            .preferenceClip(.middle)

            ArrowRow(title: "珍藏册", summary: "浏览 pixiv 网页端珍藏册") {
                onOpenCollections()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: "屏蔽管理",
                summary: mutes.entries.isEmpty ? "未屏蔽任何作品、画师或标签" : "已屏蔽 \(mutes.entries.count) 项"
            ) {
                onOpenMutes()
            }
            .preferenceClip(.middle)

            BasicRow(title: "排行来源", summary: "pixiv.net / ranking.php")
                .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var aiGroup: some View {
        SettingsGroup(title: "AI") {
            BasicRow(title: "AI 翻译", summary: aiSummary) {
                onOpenAiTranslate()
            }
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var aboutGroup: some View {
        SettingsGroup(title: "关于") {
            ArrowRow(title: "关于 Pexiov", summary: "v\(AppInfo.version)") {
                onOpenAbout()
            }
            .preferenceClip(.single)
        }
    }
}
