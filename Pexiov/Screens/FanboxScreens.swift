import SwiftUI
import UIKit
import PexiovCore

// MARK: - FANBOX 首页（关注 / 推荐）

@MainActor
struct FanboxHomeScreen: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.pexiovColors) private var colors

    @State private var scrollOffset: CGFloat = 0
    @State private var tab = 0
    @State private var limit = 12
    @State private var creators: [FanboxCreator] = []
    @State private var official: [FanboxPost] = []
    @State private var loading = true
    @State private var loadingMore = false
    @State private var error: String?
    @State private var endReached = false
    @State private var attempt = 0
    @State private var officialAttempt = 0
    @State private var recommendedMoreError: String?

    @State private var followCreators: [FanboxCreator] = []
    @State private var followPosts: [FanboxPost] = []
    @State private var followLoading = false
    @State private var followError: String?
    @State private var followAttempt = 0
    @State private var followOwner: Int64 = 0

    private var loggedIn: Bool {
        auth.isLoggedIn && auth.userId > 0
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    NexioSegmentedControl(
                        options: [L10n.followFollow, L10n.commonForYou],
                        selectedIndex: tab,
                        selectOnPress: true
                    ) { index in
                        tab = index
                    }
                    searchEntry
                    if tab == 0 {
                        followSection
                    } else {
                        recommendedSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                .padding(.bottom, 32)
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: "FANBOX",
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "arrow.clockwise", label: L10n.commonRefresh, size: 40, iconSize: 17) {
                        if tab == 0 {
                            followAttempt += 1
                        } else {
                            attempt += 1
                            officialAttempt += 1
                        }
                    }
                    .disabled(loading || followLoading)
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: attempt) {
            await loadRecommended()
        }
        .task(id: officialAttempt) {
            await loadOfficial(force: officialAttempt > 0)
        }
        .task(id: "\(tab)|\(loggedIn)|\(auth.userId)|\(followAttempt)") {
            let uid = loggedIn ? auth.userId : 0
            if followOwner != uid {
                followOwner = uid
                followCreators = []
                followPosts = []
                followError = nil
            }
            await loadFollowing()
        }
    }

    private var searchEntry: some View {
        NexioCard(cornerRadius: 18, padding: 12) {
            Button {
                Haptics.shared.impact(.light)
                router.push(.fanboxSearch(""))
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant)
                    Text("🔍 \(L10n.fanboxSearchCreatorsAndTags)")
                        .font(.system(size: 14))
                        .foregroundStyle(colors.onSurface)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant.opacity(0.6))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var followSection: some View {
        if !loggedIn {
            NexioCard(cornerRadius: 20, padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.fanboxAfterLoggingInToPixiv2)
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: L10n.commonSignIn2, primary: true) {
                        router.push(.login)
                    }
                }
            }
        } else if followLoading && followCreators.isEmpty {
            loadingRow
        } else if let followError, followCreators.isEmpty {
            errorBlock(followError) {
                followAttempt += 1
            }
        } else if followCreators.isEmpty && !followLoading {
            StateCard(text: L10n.fanboxNoneOfTheCreatorsYou)
        } else {
            HStack(spacing: 8) {
                SmallTitle(text: "\(L10n.fanboxCreatorsIFollow) · \(followCreators.count)")
                FlatTextButton(text: L10n.fanboxViewAll) {
                    router.push(.fanboxFollowing)
                }
            }
            if let followError, !followError.isEmpty {
                HStack(spacing: 8) {
                    Text(followError)
                        .font(.system(size: 11.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                    FlatTextButton(text: L10n.commonRetry) {
                        followAttempt += 1
                    }
                }
                .padding(.horizontal, 4)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(followCreators) { creator in
                        Button {
                            Haptics.shared.impact(.light)
                            router.push(.fanboxCreator(creator.creatorId))
                        } label: {
                            VStack(spacing: 4) {
                                FanboxImage(url: creator.iconUrl, maxPixel: 160)
                                    .frame(width: 52, height: 52)
                                    .clipShape(Circle())
                                Text(creator.name)
                                    .font(.system(size: 11))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(1)
                                    .frame(width: 68)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            if followPosts.isEmpty {
                if !followLoading {
                    Text(L10n.fanboxFollowedCreatorsHaveNotPosted)
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .padding(.vertical, 8)
                }
            } else {
                SmallTitle(text: L10n.fanboxLatestPostsFromFollowedCreators)
                ForEach(followPosts) { post in
                    FanboxPostCard(post: post) {
                        router.push(.fanboxPost(post.id, post.title))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var recommendedSection: some View {
        if loading && creators.isEmpty {
            loadingRow
        }
        if let error, creators.isEmpty {
            errorBlock(error) {
                attempt += 1
            }
        }
        if !creators.isEmpty {
            SmallTitle(text: L10n.fanboxRecommendedCreators)
            ForEach(creators) { creator in
                FanboxCreatorTile(creator: creator) {
                    router.push(.fanboxCreator(creator.creatorId))
                }
            }
            if loadingMore {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else if let recommendedMoreError {
                VStack(spacing: 8) {
                    Text(recommendedMoreError)
                        .font(.system(size: 11.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                    FlatTextButton(text: L10n.commonRetry) {
                        loadMoreRecommended()
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } else if !endReached {
                FlatTextButton(text: L10n.fanboxViewMore) {
                    loadMoreRecommended()
                }
                .frame(maxWidth: .infinity)
            }
        }
        if !official.isEmpty {
            SmallTitle(text: L10n.fanboxLatestNewsFromFanbox)
            ForEach(official) { post in
                FanboxPostCard(post: post) {
                    router.push(.fanboxPost(post.id, post.title))
                }
            }
        }
    }

    private var loadingRow: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text(L10n.commonLoading2)
                .font(.system(size: 12))
                .foregroundStyle(colors.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private func errorBlock(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            StateCard(text: message)
            FlatTextButton(text: L10n.commonRetry, primary: true) {
                retry()
            }
        }
    }

    private func loadRecommended() async {
        if creators.isEmpty { loading = true }
        error = nil
        recommendedMoreError = nil
        do {
            let list = try await FanboxService.shared.recommendedCreators(limit: limit)
            guard !Task.isCancelled else { return }
            creators = list
            if list.count < limit || list.count >= 60 {
                endReached = true
            } else {
                endReached = false
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            if creators.isEmpty { self.error = FanboxService.message(for: error) }
        }
        loadingMore = false
        loading = false
    }

    private func loadMoreRecommended() {
        guard !loading, !loadingMore, !endReached else { return }
        let next = min(limit * 2, 60)
        if next == limit {
            endReached = true
            return
        }
        loadingMore = true
        recommendedMoreError = nil
        let requested = next
        Task { @MainActor in
            defer { loadingMore = false }
            do {
                let list = try await FanboxService.shared.recommendedCreators(limit: requested)
                guard !Task.isCancelled else { return }
                creators = list
                limit = requested
                endReached = list.count < requested || list.count >= 60
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                // 失败时不推进 limit，保留当前列表与页数，给尾部重试入口。
                recommendedMoreError = FanboxService.message(for: error)
            }
        }
    }

    private func loadOfficial(force: Bool = false) async {
        guard force || official.isEmpty else { return }
        do {
            let list = try await FanboxService.shared.officialPosts(limit: 5)
            guard !Task.isCancelled else { return }
            official = list
        } catch {
            // 官方消息非关键路径，失败保留已有内容；下一次手动刷新会再次尝试。
        }
    }

    private func loadFollowing() async {
        guard tab == 0, loggedIn else {
            followLoading = false
            return
        }
        followLoading = true
        followError = nil
        do {
            let force = followAttempt > 0
            let people = try await FanboxService.shared.followingCreators(force: force)
            let posts = try await FanboxService.shared.followingFeed(force: force)
            guard !Task.isCancelled else { return }
            followCreators = people
            followPosts = posts
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            followError = FanboxService.message(for: error)
        }
        followLoading = false
    }
}

// MARK: - FANBOX 我关注的作者

@MainActor
struct FanboxFollowingScreen: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.pexiovColors) private var colors

    @State private var creators: [FanboxCreator] = []
    @State private var loading = true
    @State private var error: String?
    @State private var attempt = 0
    @State private var ownerSeen: Int64 = 0
    @State private var scrollOffset: CGFloat = 0

    private var loggedIn: Bool {
        auth.isLoggedIn && auth.userId > 0
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    if !loggedIn {
                        StateCard(text: L10n.fanboxAfterLoggingInToPixiv)
                        FlatTextButton(text: L10n.commonSignIn2, primary: true) {
                            router.push(.login)
                        }
                        .frame(maxWidth: .infinity)
                    } else if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(L10n.commonLoading2)
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    } else if let error {
                        VStack(spacing: 8) {
                            StateCard(text: error)
                            FlatTextButton(text: L10n.commonRetry, primary: true) {
                                attempt += 1
                            }
                        }
                    } else if creators.isEmpty {
                        StateCard(text: L10n.fanboxNoneOfTheCreatorsYou)
                    } else {
                        ForEach(creators) { creator in
                            FanboxCreatorRow(creator: creator) {
                                router.push(.fanboxCreator(creator.creatorId))
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                .padding(.bottom, 32)
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.fanboxCreatorsIFollow,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "arrow.clockwise", label: L10n.commonRefresh, size: 40, iconSize: 17) {
                        attempt += 1
                    }
                    .disabled(loading)
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: "\(loggedIn)|\(auth.userId)|\(attempt)") {
            let uid = loggedIn ? auth.userId : 0
            if ownerSeen != uid {
                ownerSeen = uid
                creators = []
                error = nil
                loading = loggedIn
            }
            await load()
        }
    }

    private func load() async {
        error = nil
        guard loggedIn else {
            creators = []
            loading = false
            return
        }
        loading = true
        creators = []
        do {
            let force = attempt > 0
            let result = try await FanboxService.shared.followingCreators(force: force)
            guard !Task.isCancelled else { return }
            creators = result
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            self.error = FanboxService.message(for: error)
        }
        loading = false
    }
}
