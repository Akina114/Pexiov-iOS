import SwiftUI
import PexiovCore

/// 关注的作者（对应原版 `FollowingScreen.kt`）：公开 / 匿名关注列表，按作者展示最近作品缩略图。
@MainActor
struct FollowingScreen: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.pexiovColors) private var colors

    @State private var selected = 0
    @State private var page: FollowingPage?
    @State private var loading = false
    @State private var failedOffset: Int?
    @State private var scrollOffset: CGFloat = 0
    @State private var generation = 0

    private var owner: Int64 {
        auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
    }

    private var visibility: FollowVisibility {
        selected == 0 ? .public : .private
    }

    private var authors: [FollowedAuthor] {
        (page?.authors ?? []).filter { !mutes.hiddenUser($0.user.userId) }
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 12) {
                        NexioSegmentedControl(options: [L10n.commonPublic, L10n.followPrivate], selectedIndex: selected) { index in
                            selected = index
                        }
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                    .padding(.bottom, 24)
                }
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.followFollowing,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "arrow.clockwise", label: L10n.followRefreshFollowingList, size: 40, iconSize: 17) {
                        Task { await load(offset: 0, reset: true) }
                    }
                    .disabled(loading)
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: "\(owner)|\(selected)") {
            await load(offset: 0, reset: true)
        }
    }

    @ViewBuilder
    private var content: some View {
        if owner <= 0 {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.followSignInToPixivTo)
                    .font(.system(size: 13))
                    .foregroundStyle(colors.onSurfaceVariant)
                FlatTextButton(text: L10n.commonSignIn) {
                    router.push(.login)
                }
            }
            .padding(.top, 24)
        } else if failedOffset == 0 {
            retryView
        } else {
            ForEach(authors, id: \.user.userId) { author in
                FollowingCard(author: author, onOpenUser: {
                    router.push(.user(author.user.userId))
                }, onOpenSettings: {
                    router.push(.settings)
                }, onOpenWork: { work in
                    router.pushDetail(work)
                })
            }
            tail
        }
    }

    private var retryView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.followCouldnTLoadTheList)
                .font(.system(size: 13))
                .foregroundStyle(colors.onSurfaceVariant)
            FlatTextButton(text: L10n.commonRetry) {
                Task { await load(offset: 0, reset: true) }
            }
        }
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var tail: some View {
        let next = page?.nextOffset
        VStack(spacing: 8) {
            if let failure = failedOffset {
                if failure > 0 {
                    Text(L10n.followCouldnTLoadTheList)
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: L10n.commonRetry) {
                        Task { await load(offset: failure, reset: false) }
                    }
                }
            } else if page == nil {
                // 首次加载/切换分组时 page 还是 nil，不能当成“列表为空”去提示被屏蔽
                ProgressView()
                    .padding(.vertical, 12)
            } else if let next {
                ProgressView()
                    .padding(.vertical, 12)
                    .task(id: next) {
                        await load(offset: next, reset: false)
                    }
            } else if page?.authors.isEmpty == true {
                hint(L10n.followNoAuthorsFollowedHereYet)
            } else if authors.isEmpty {
                hint(L10n.followAllArtistsYouFollowAre)
            } else {
                hint(L10n.followYouVeReachedTheEnd)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(colors.onSurfaceVariant)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
    }

    private func load(offset: Int, reset: Bool) async {
        let account = owner
        guard account > 0, account == (auth.isLoggedIn ? auth.userId : 0) else { return }
        let activeVisibility = visibility
        if reset {
            generation += 1
            page = nil
            failedOffset = nil
            loading = false
        } else {
            guard !loading, offset == page?.nextOffset else { return }
            failedOffset = nil
        }
        let token = generation
        loading = true
        do {
            let result = try await FollowService.shared.following(
                account: account,
                visibility: activeVisibility,
                offset: offset
            )
            guard token == generation, account == owner, activeVisibility == visibility else { return }
            if offset == 0 {
                page = result
            } else if let current = page {
                page = current.append(result)
            }
        } catch is CancellationError {
            return
        } catch {
            guard token == generation, account == owner else { return }
            failedOffset = offset
        }
        if token == generation {
            loading = false
        }
    }
}

@MainActor
private struct FollowingCard: View {
    let author: FollowedAuthor
    let onOpenUser: () -> Void
    let onOpenSettings: () -> Void
    let onOpenWork: (Illust) -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        let user = author.user
        let works = Array(ContentFilter.visible(author.works).prefix(3))
        let totalPreviewCount = min(author.works.count, 3)
        let hiddenCount = max(0, totalPreviewCount - works.count)
        NexioCard(cornerRadius: 20, padding: 12) {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    Haptics.shared.impact(.light)
                    onOpenUser()
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(colors.primaryContainer)
                            Text(String(user.name.prefix(1)))
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(colors.onPrimaryContainer)
                            if !user.avatarUrl.isEmpty {
                                RemoteImage(url: user.avatarUrl, contentMode: .fill) {
                                    Color.clear
                                }
                                .frame(width: 44, height: 44)
                                .clipShape(Circle())
                            }
                        }
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            Text(user.name)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(1)
                            Text(author.account.isEmpty ? "UID \(user.userId)" : "@\(author.account)")
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if !works.isEmpty {
                    let items = works
                    let hiddenSlots = min(hiddenCount, max(0, 3 - items.count))
                    // 每格尺寸由透明的 1:1 Color.clear 占位撑出，图片只放在 overlay 里：
                    // RemoteImage 在 .fill 下会按原图比例上报超出提议尺寸的大小，
                    // 且加载前后上报尺寸不同；若让它直接参与 HStack 分配宽度会把整行撑爆溢出屏幕。
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { index in
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                                .frame(maxWidth: .infinity)
                                .overlay {
                                    if index < items.count {
                                        let work = items[index]
                                        Button {
                                            Haptics.shared.impact(.light)
                                            onOpenWork(work)
                                        } label: {
                                            RemoteImage(url: work.thumbUrl, contentMode: .fill) {
                                                colors.surfaceVariant
                                            }
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                            .clipped()
                                        }
                                        .buttonStyle(.plain)
                                    } else if index < items.count + hiddenSlots {
                                        Button {
                                            Haptics.shared.impact(.light)
                                            onOpenSettings()
                                        } label: {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(colors.surfaceVariant)
                                                .overlay {
                                                    Image(systemName: "eye.slash")
                                                        .font(.system(size: 16, weight: .medium))
                                                        .foregroundStyle(colors.onSurfaceVariant)
                                                }
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(L10n.followYourSettingsHideTheseWorks)
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                } else if hiddenCount > 0 {
                    Button {
                        Haptics.shared.impact(.light)
                        onOpenSettings()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "eye.slash")
                                .font(.system(size: 13, weight: .medium))
                            Text(L10n.followYourSettingsHideTheseWorks)
                                .font(.system(size: 12.5))
                            Spacer(minLength: 0)
                            Text(L10n.followGoToSettings)
                                .font(.system(size: 12))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(colors.onSurfaceVariant)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            colors.surfaceVariant,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
