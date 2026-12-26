import SwiftUI
import PexiovCore

/// 我的（对应原版 `SettingsScreen.kt`）：资料卡、账号与浏览入口；设备偏好都在二级设置页。
@MainActor
struct SettingsScreen: View {
    let onOpenAbout: () -> Void
    let onLogin: () -> Void
    var onOpenMutes: () -> Void = {}
    var onOpenHistory: () -> Void = {}
    var onOpenSeriesShelf: () -> Void = {}
    var onOpenCollections: () -> Void = {}
    var onOpenFollowing: () -> Void = {}
    var onOpenAccount: () -> Void = {}
    var onOpenTokenLogin: () -> Void = {}
    var onOpenDownloads: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    var onOpenFeatureLog: () -> Void = {}
    var onOpenFanbox: () -> Void = {}
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var series = SeriesStore.shared
    @ObservedObject private var downloads = DownloadQueue.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var history = HistoryStore.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @State private var confirmLogout = false
    @State private var syncing = false
    @State private var syncingPrivate = false
    @State private var myProfile: MyProfile?
    @StateObject private var toast = ToastPresenter()

    private var followedCount: Int {
        series.entries.values.filter { $0.owner == series.currentOwner && $0.followed }.count
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 8) {
                        if auth.isLoggedIn {
                            profileCard
                        }
                        accountGroup
                        browseGroup
                        settingsGroup
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, mainTopPadding(metrics))
                    .padding(.bottom, mainBottomPadding(metrics))
                }
            }
            .trackScrollOffset { onScrollOffset($0) }

            if confirmLogout {
                OverlayDialog(title: I18n.t("退出登录？"), summary: I18n.t("本地星标会保留，账号同步与 R18 排行将不可用")) {
                    HStack(spacing: 12) {
                        FlatTextButton(text: I18n.t("取消"), fullWidth: true) {
                            confirmLogout = false
                        }
                        FlatTextButton(text: I18n.t("退出"), primary: true, fullWidth: true) {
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
        .task(id: "\(auth.isLoggedIn)|\(auth.userId)") {
            myProfile = nil
            guard auth.isLoggedIn else { return }
            myProfile = await PixivRepository.shared.myProfile()
        }
    }

    @ViewBuilder
    private var profileCard: some View {
        let name = auth.userName.isEmpty ? (myProfile?.name.isEmpty == false ? (myProfile?.name ?? "") : I18n.t("已登录")) : auth.userName
        let avatar = myProfile?.avatarUrl.isEmpty == false ? (myProfile?.avatarUrl ?? "") : auth.userAvatar
        NexioCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Haptics.shared.impact(.light)
                    onOpenAccount()
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(colors.primaryContainer)
                            Text(String(name.isEmpty ? "?" : String(name.prefix(1))))
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(colors.onPrimaryContainer)
                            if !avatar.isEmpty {
                                RemoteImage(url: avatar, contentMode: .fill) {
                                    Color.clear
                                }
                                .frame(width: 44, height: 44)
                                .clipShape(Circle())
                            }
                        }
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(1)
                                if auth.isPremium {
                                    Text(I18n.t("会员"))
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(colors.onPrimaryContainer)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule(style: .continuous).fill(colors.primaryContainer))
                                }
                            }
                            Text("UID \(auth.userId)" + ((myProfile?.totalIllusts ?? 0) > 0 ? I18n.f(" · {0} 作品", String(describing: myProfile?.totalIllusts ?? 0)) : ""))
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(colors.onSurfaceVariant.opacity(0.6))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if let comment = myProfile?.comment, !comment.isEmpty {
                    BioText(text: comment, maxLines: 4)
                }

            }
        }
    }

    @ViewBuilder
    private var accountGroup: some View {
        SettingsGroup(title: I18n.t("账号")) {
            if auth.isLoggedIn {
                ArrowRow(
                    title: I18n.t("账号资料与登录凭证"),
                    summary: auth.userName.isEmpty ? I18n.t("查看账号资料") : auth.userName
                ) {
                    onOpenAccount()
                }
                .preferenceClip(.first)

                ArrowRow(
                    title: syncing ? I18n.t("正在同步公开收藏…") : I18n.t("同步公开收藏"),
                    summary: I18n.t("这里只取回公开收藏，不会批量上传本地星标喵")
                ) {
                    guard !syncing else { return }
                    syncing = true
                    Task {
                        let result = await favorites.syncPublic()
                        syncing = false
                        switch result {
                        case .success(let count):
                            toast.show(I18n.f("已同步公开收藏 · {0}", String(describing: count)))
                        case .failure:
                            toast.show(I18n.t("同步失败，已保留原有收藏"))
                        }
                    }
                }
                .preferenceClip(.middle)

                ArrowRow(
                    title: syncingPrivate ? I18n.t("正在同步私密收藏…") : I18n.t("同步私密收藏"),
                    summary: I18n.t("拉取全部私密收藏到本地；只读取，不修改 pixiv 收藏")
                ) {
                    guard !syncingPrivate else { return }
                    syncingPrivate = true
                    Task {
                        let result = await favorites.syncPrivate()
                        syncingPrivate = false
                        switch result {
                        case .success(let count):
                            toast.show(I18n.f("已同步私密收藏 · {0}", String(describing: count)))
                        case .failure:
                            toast.show(I18n.t("同步失败，已保留原有收藏"))
                        }
                    }
                }
                .preferenceClip(.middle)

                autoSyncRow
                    .preferenceClip(.middle)

                ArrowRow(
                    title: I18n.t("关注的作者") + (myProfile?.followingCount.map { " · \($0)" } ?? ""),
                    summary: I18n.t("看看关注的作者最近画了什么喵")
                ) {
                    onOpenFollowing()
                }
                .preferenceClip(.middle)

                ArrowRow(title: I18n.t("退出登录")) {
                    confirmLogout = true
                }
                .preferenceClip(.last)
            } else {
                ArrowRow(title: I18n.t("登录 pixiv"), summary: I18n.t("同步收藏、解锁 R18 排行喵")) {
                    onLogin()
                }
                .preferenceClip(.first)

                ArrowRow(title: I18n.t("使用 Refresh Token 登录"), summary: I18n.t("手里有令牌就直接进，不用开网页喵")) {
                    onOpenTokenLogin()
                }
                .preferenceClip(.middle)

                autoSyncRow
                    .preferenceClip(.last)
            }
        }
    }

    private var autoSyncRow: some View {
        SwitchRow(
            title: I18n.t("登录后自动同步本地星标"),
            summary: favorites.localStarsSyncing
                ? I18n.t("正在把本地星标补存为 pixiv 私密收藏…")
                : I18n.t("登录时把本地星标补存为 pixiv 私密收藏；已有收藏和标签保持不变"),
            isOn: Binding(
                get: { settings.autoSyncFavorites },
                set: { newValue in
                    settings.updateAutoSyncFavorites(newValue)
                    if newValue {
                        favorites.syncLocalStarsIfNeeded()
                    } else {
                        favorites.cancelLocalStarsSync()
                    }
                }
            )
        )
    }

    @ViewBuilder
    private var browseGroup: some View {
        SettingsGroup(title: I18n.t("浏览")) {
            ArrowRow(title: "FANBOX", summary: I18n.t("看看 pixiv 关注里开了 FANBOX 的作者和新投稿喵")) {
                onOpenFanbox()
            }
            .preferenceClip(.first)

            ArrowRow(title: I18n.t("珍藏册"), summary: I18n.t("网页端的收藏集，插画小说都能装喵")) {
                onOpenCollections()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: I18n.t("浏览历史"),
                summary: history.entries.isEmpty ? I18n.t("还没有浏览记录") : I18n.f("{0} 条记录 · 含小说进度", String(describing: history.entries.count))
            ) {
                onOpenHistory()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: I18n.t("系列追更"),
                summary: followedCount > 0 ? I18n.f("已追更 {0} 部系列", String(describing: followedCount)) : I18n.t("漫画和小说有新篇了吗？去瞧瞧吧")
            ) {
                onOpenSeriesShelf()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: I18n.t("下载队列"),
                summary: downloads.state.pages.isEmpty
                    ? I18n.t("还没有下载任务")
                    : I18n.f("等待 {0} · 已保存 {1} · 失败 {2}", String(describing: downloads.waitingCount), String(describing: downloads.savedCount), String(describing: downloads.failedCount))
            ) {
                onOpenDownloads()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: I18n.t("屏蔽管理"),
                summary: mutes.entries.isEmpty ? I18n.t("未屏蔽任何作品、画师或标签") : I18n.f("已屏蔽 {0} 项", String(describing: mutes.entries.count))
            ) {
                onOpenMutes()
            }
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var settingsGroup: some View {
        SettingsGroup(title: I18n.t("设置")) {
            ArrowRow(title: I18n.t("设置"), summary: I18n.t("外观、数据、缓存、翻译和提醒，都在里面喵")) {
                onOpenSettings()
            }
            .preferenceClip(.first)

            ArrowRow(title: I18n.t("功能日志录制"), summary: I18n.t("手动记录操作轨迹，崩溃后自动恢复，方便排查问题喵")) {
                onOpenFeatureLog()
            }
            .preferenceClip(.middle)

            ArrowRow(title: I18n.t("关于 Pexiov"), summary: "v\(AppInfo.version)") {
                onOpenAbout()
            }
            .preferenceClip(.last)
        }
    }
}
