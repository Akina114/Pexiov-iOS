import SwiftUI
import PexiovCore

/// 珍藏册列表（对应原版 `CollectionsScreen.kt`）：
/// 官方只给了网页 ajax：按推荐标签筛（tags[0]=），两列卡片分页展示。
@MainActor
struct CollectionsScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @Environment(\.openURL) private var openURL

    @State private var items: [CollectionItem] = []
    @State private var tags: [String] = []
    @State private var selected = ""
    @State private var offset = 0
    @State private var loading = false
    @State private var endReached = false
    @State private var didInit = false
    @State private var generation = 0
    @State private var scrollOffset: CGFloat = 0

    private let webURL = URL(string: "https://www.pixiv.net/collections")

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 12) {
                        if !tags.isEmpty {
                            chipRow
                        }
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                    .padding(.bottom, 32)
                }
            }
            .trackScrollOffset { scrollOffset = $0 }
            .refreshable {
                await load(reset: true)
            }

            DetailTopBar(
                title: L10n.collectionCollections,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task {
            guard !didInit else { return }
            didInit = true
            tags = await CollectionService.shared.recommendedTags()
            selected = tags.first ?? ""
            await load(reset: true)
        }
    }

    private var chipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    let active = tag == selected
                    Button {
                        Haptics.shared.impact(.light)
                        selected = active ? "" : tag
                        Task { await load(reset: true) }
                    } label: {
                        Text(tag)
                            .font(.system(size: 11, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? colors.onPrimaryContainer : colors.onSurfaceVariant)
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(active ? colors.primaryContainer : colors.surfaceVariant.opacity(0.5))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if items.isEmpty && loading {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
        } else if items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.collectionNoCollectionsYetPullTo)
                    .font(.system(size: 13))
                    .foregroundStyle(colors.onSurfaceVariant)
                FlatTextButton(text: L10n.collectionOpenOnWeb) {
                    if let webURL { openURL(webURL) }
                }
            }
            .padding(.top, 24)
        } else {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12),
                ],
                spacing: 12
            ) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    CollectionCard(item: item) {
                        router.push(.collection(item))
                    }
                    .onAppear {
                        if index >= items.count - 4 {
                            Task { await load(reset: false) }
                        }
                    }
                }
            }
            Text(endReached ? L10n.collectionEndOfList : L10n.commonLoading)
                .font(.system(size: 11))
                .foregroundStyle(colors.onSurfaceVariant)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        }
    }

    private func load(reset: Bool) async {
        if !reset && (loading || endReached) { return }
        if reset { generation += 1 }
        let token = generation
        loading = true
        let nextOffset = reset ? 0 : offset
        let queryTags = selected.isEmpty ? [] : [selected]
        let batch = await CollectionService.shared.search(tags: queryTags, offset: nextOffset)
        guard token == generation else { return }
        if reset {
            items = batch
            offset = batch.count
        } else {
            let existing = Set(items.map(\.id))
            items += batch.filter { !existing.contains($0.id) }
            offset += batch.count
        }
        endReached = batch.isEmpty
        loading = false
    }
}

@MainActor
private struct CollectionCard: View {
    let item: CollectionItem
    let onClick: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            onClick()
        } label: {
            VStack(spacing: 0) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        RemoteImage(url: item.coverUrl, contentMode: .fill) {
                            colors.surfaceVariant
                        }
                    }
                    .clipped()
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(2, reservesSpace: true)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        RemoteImage(url: item.userAvatar, contentMode: .fill) {
                            colors.surfaceVariant
                        }
                        .frame(width: 16, height: 16)
                        .clipShape(Circle())
                        Text(item.userName)
                            .font(.system(size: 11))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(1)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(colors.surfaceVariant.opacity(0.4))
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// 珍藏册详情（对应原版 `CollectionDetailScreen.kt`）：一册里的作品瓦片。
/// 插画点进去是应用内详情页；小说官方没给 App 接口，只能开浏览器。
@MainActor
struct CollectionDetailScreen: View {
    let item: CollectionItem

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @Environment(\.openURL) private var openURL

    @State private var works: [CollectionWork] = []
    @State private var loading = true
    @State private var scrollOffset: CGFloat = 0
    @State private var openingIllustId: Int64 = 0

    private let repository = PixivRepository.shared

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 12) {
                        if works.isEmpty && loading {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 48)
                        } else if works.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(L10n.collectionCouldnTLoadThisCollection)
                                    .font(.system(size: 13))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                FlatTextButton(text: L10n.collectionOpenOnWeb) {
                                    openWeb()
                                }
                            }
                            .padding(.top, 24)
                        } else {
                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: 12),
                                    GridItem(.flexible(), spacing: 12),
                                ],
                                spacing: 12
                            ) {
                                ForEach(works) { work in
                                    workTile(work)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                    .padding(.bottom, 32)
                }
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: item.title.isEmpty ? L10n.collectionCollections : item.title,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "safari", label: L10n.collectionOpenOnWeb, size: 40, iconSize: 17) {
                        openWeb()
                    }
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: item.id) {
            loading = true
            works = await CollectionService.shared.detail(id: item.id)
            loading = false
        }
    }

    private func workTile(_ work: CollectionWork) -> some View {
        Button {
            Haptics.shared.impact(.light)
            open(work)
        } label: {
            VStack(spacing: 0) {
                Color.clear
                    .aspectRatio(0.72, contentMode: .fit)
                    .overlay {
                        RemoteImage(url: work.imageUrl, contentMode: .fill) {
                            colors.surfaceVariant
                        }
                    }
                    .clipped()
                    .overlay {
                        if openingIllustId == work.id {
                            ProgressView()
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(work.title.isEmpty ? L10n.collectionArtwork(String(describing: work.id)) : work.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(2, reservesSpace: true)
                        .multilineTextAlignment(.leading)
                    Text(work.userName)
                        .font(.system(size: 10.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(colors.surfaceVariant.opacity(0.35))
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func open(_ work: CollectionWork) {
        if work.kind == "illust" {
            guard openingIllustId == 0 else { return }
            openingIllustId = work.id
            Task {
                let illust = await repository.illustDetail(id: work.id)
                openingIllustId = 0
                if let illust {
                    router.pushDetail(illust)
                } else if let target = URL(string: PixivUrls.artworkPage(work.id)) {
                    openURL(target)
                }
            }
        } else if let target = URL(string: PixivUrls.novelPage(work.id)) {
            openURL(target)
        }
    }

    private func openWeb() {
        if let target = URL(string: item.webUrl) { openURL(target) }
    }
}
