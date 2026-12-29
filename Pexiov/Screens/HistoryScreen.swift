import SwiftUI
import PexiovCore

/// 浏览历史（对应 Android 原版 `HistoryScreen.kt`）：作品 / 画师 / 小说，小说带阅读进度；清空同时清掉断点。
@MainActor
struct HistoryScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var history = HistoryStore.shared
    @State private var scrollOffset: CGFloat = 0
    @State private var confirmClear = false
    @State private var openingId: String?

    private let repository = PixivRepository.shared

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    if history.entries.isEmpty {
                        StateCard(text: L10n.historyNoBrowsingHistoryYet)
                            .padding(.top, 24)
                    } else {
                        NexioCard(cornerRadius: 20, padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(history.entries.enumerated()), id: \.offset) { _, entry in
                                    historyRow(entry)
                                }
                            }
                        }
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.historyHistory,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "trash", label: L10n.historyClearHistory, size: 40, iconSize: 17) {
                        confirmClear = true
                    }
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .alert(L10n.historyClearHistory2, isPresented: $confirmClear) {
            Button(L10n.commonCancel, role: .cancel) {}
            Button(L10n.commonClear, role: .destructive) {
                history.clear()
            }
        } message: {
            Text(L10n.historyNovelReadingProgressWillAlso)
        }
    }

    private func kindLabel(_ kind: HistoryKind) -> String {
        switch kind {
        case .artwork: return L10n.detailArtwork
        case .user: return L10n.commonArtist
        case .novel: return L10n.commonNovel
        }
    }

    @ViewBuilder
    private func historyRow(_ entry: HistoryEntry) -> some View {
        Button {
            open(entry)
        } label: {
            HStack(spacing: 12) {
                RemoteImage(url: entry.cover, contentMode: .fill) {
                    colors.surfaceVariant
                }
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surfaceVariant))

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.title.isEmpty ? kindLabel(entry.kind) : entry.title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(kindLabel(entry.kind))
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                        if let progress = entry.progress, entry.kind == .novel, progress.count > 0 {
                            Text(L10n.historyReadToParagraph(String(describing: progress.paragraph + 1), String(describing: progress.count)))
                                .font(.system(size: 10.5))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
                if openingId == entry.ident {
                    ProgressView()
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant.opacity(0.6))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func open(_ entry: HistoryEntry) {
        switch entry.kind {
        case .user:
            if let id = Int64(entry.id) { router.push(.user(id)) }
        case .novel:
            guard let id = Int64(entry.id) else { return }
            let novel = Novel(
                id: id,
                title: entry.title,
                userName: "",
                userId: entry.authorId,
                description: "",
                tags: entry.tags,
                textCount: 0,
                bookmarkCount: 0,
                coverUrl: entry.cover,
                createDate: ""
            )
            router.push(.novel(novel))
        case .artwork:
            guard let id = Int64(entry.id), openingId == nil else { return }
            openingId = entry.ident
            Task {
                let illust = await repository.illustDetail(id: id)
                openingId = nil
                if let illust {
                    router.pushDetail(illust)
                }
            }
        }
    }
}
