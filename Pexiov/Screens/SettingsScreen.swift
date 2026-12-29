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
                OverlayDialog(title: L10n.settingsSignOut3, summary: L10n.settingsLocalFavoritesWillStayOn) {
                    HStack(spacing: 12) {
                        FlatTextButton(text: L10n.commonCancel, fullWidth: true) {
                            confirmLogout = false
                        }
                        FlatTextButton(text: L10n.settingsSignOut, primary: true, fullWidth: true) {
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
        let name = auth.userName.isEmpty ? (myProfile?.name.isEmpty == false ? (myProfile?.name ?? "") : L10n.settingsSignedIn) : auth.userName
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
                                    Text(L10n.settingsPremium)
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(colors.onPrimaryContainer)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule(style: .continuous).fill(colors.primaryContainer))
                                }
                            }
                            Text("UID \(auth.userId)" + ((myProfile?.totalIllusts ?? 0) > 0 ? L10n.settingsWorks(myProfile?.totalIllusts ?? 0) : ""))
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
        SettingsGroup(title: L10n.accountAccount) {
            if auth.isLoggedIn {
                ArrowRow(
                    title: L10n.settingsAccountDetailsSignInCredentials,
                    summary: auth.userName.isEmpty ? L10n.settingsViewAccountDetails : auth.userName
                ) {
                    onOpenAccount()
                }
                .preferenceClip(.first)

                ArrowRow(
                    title: syncing ? L10n.settingsSyncingPublicBookmarks : L10n.settingsSyncPublicBookmarks,
                    summary: L10n.settingsImportPublicBookmarksWithoutUploading
                ) {
                    guard !syncing else { return }
                    syncing = true
                    Task {
                        let result = await favorites.syncPublic()
                        syncing = false
                        switch result {
                        case .success(let count):
                            toast.show(L10n.settingsPublicBookmarksSynced(String(describing: count)))
                        case .failure:
                            toast.show(L10n.settingsSyncFailedExistingBookmarksWere)
                        }
                    }
                }
                .preferenceClip(.middle)

                ArrowRow(
                    title: syncingPrivate ? L10n.settingsSyncingPrivateBookmarks : L10n.settingsSyncPrivateBookmarks,
                    summary: L10n.settingsFetchAllPrivateBookmarksLocally
                ) {
                    guard !syncingPrivate else { return }
                    syncingPrivate = true
                    Task {
                        let result = await favorites.syncPrivate()
                        syncingPrivate = false
                        switch result {
                        case .success(let count):
                            toast.show(L10n.settingsSyncedPrivateBookmarks(String(describing: count)))
                        case .failure:
                            toast.show(L10n.settingsSyncFailedExistingBookmarksWere)
                        }
                    }
                }
                .preferenceClip(.middle)

                autoSyncRow
                    .preferenceClip(.middle)

                ArrowRow(
                    title: L10n.followFollowing + (myProfile?.followingCount.map { " · \($0)" } ?? ""),
                    summary: L10n.settingsSeeRecentWorksByArtists
                ) {
                    onOpenFollowing()
                }
                .preferenceClip(.middle)

                ArrowRow(title: L10n.settingsSignOut2) {
                    confirmLogout = true
                }
                .preferenceClip(.last)
            } else {
                ArrowRow(title: L10n.authSignInToPixiv, summary: L10n.settingsSyncBookmarksUnlockR18) {
                    onLogin()
                }
                .preferenceClip(.first)

                ArrowRow(title: L10n.accountSignInWithARefresh, summary: L10n.settingsGotATokenPasteIt) {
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
            title: L10n.settingsAutoSyncLocalFavoritesOn,
            summary: favorites.localStarsSyncing
                ? L10n.settingsSavingLocalFavoritesAsPrivate
                : L10n.settingsOnSignInSaveLocal,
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
        SettingsGroup(title: L10n.commonBrowse) {
            ArrowRow(title: "FANBOX", summary: L10n.settingsSeeCreatorsYouFollowOn) {
                onOpenFanbox()
            }
            .preferenceClip(.first)

            ArrowRow(title: L10n.collectionCollections, summary: L10n.settingsWebCollectionsArtAndNovels) {
                onOpenCollections()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: L10n.historyHistory,
                summary: history.entries.isEmpty ? L10n.historyNoBrowsingHistoryYet : L10n.settingsEntriesIncludesNovelProgress(history.entries.count)
            ) {
                onOpenHistory()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: L10n.settingsFollowedSeries,
                summary: followedCount > 0 ? L10n.settingsFollowingSeries(followedCount) : L10n.settingsOpenYourShelfAndI
            ) {
                onOpenSeriesShelf()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: L10n.commonDownloadQueue,
                summary: downloads.state.pages.isEmpty
                    ? L10n.settingsNoDownloadsYet
                    : L10n.downloadWaitingSavedFailed(String(describing: downloads.waitingCount), String(describing: downloads.savedCount), String(describing: downloads.failedCount))
            ) {
                onOpenDownloads()
            }
            .preferenceClip(.middle)

            ArrowRow(
                title: L10n.muteManageMutes,
                summary: mutes.entries.isEmpty ? L10n.settingsNoMutedWorksArtistsOr : L10n.settingsItemsMuted(mutes.entries.count)
            ) {
                onOpenMutes()
            }
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var settingsGroup: some View {
        SettingsGroup(title: L10n.commonSettings) {
            ArrowRow(title: L10n.commonSettings, summary: L10n.settingsAppearanceDataCacheTranslationAnd) {
                onOpenSettings()
            }
            .preferenceClip(.first)

            ArrowRow(title: L10n.logFeatureLogRecording, summary: L10n.settingsManuallyRecordActivityAutoRecover) {
                onOpenFeatureLog()
            }
            .preferenceClip(.middle)

            ArrowRow(title: L10n.settingsAboutPexiov, summary: "v\(AppInfo.version)") {
                onOpenAbout()
            }
            .preferenceClip(.last)
        }
    }
}
