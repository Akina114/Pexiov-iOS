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
                        StateCard(text: I18n.t("还没有浏览记录"))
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
                title: I18n.t("浏览历史"),
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "trash", label: I18n.t("清空历史"), size: 40, iconSize: 17) {
                        confirmClear = true
                    }
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .alert(I18n.t("清空浏览历史？"), isPresented: $confirmClear) {
            Button(I18n.t("取消"), role: .cancel) {}
            Button(I18n.t("清空"), role: .destructive) {
                history.clear()
            }
        } message: {
            Text(I18n.t("小说阅读进度也会一起清除"))
        }
    }

    private func kindLabel(_ kind: HistoryKind) -> String {
        switch kind {
        case .artwork: return I18n.t("作品")
        case .user: return I18n.t("画师")
        case .novel: return I18n.t("小说")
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
                            Text(I18n.f("· 读到第 {0}/{1} 段", String(describing: progress.paragraph + 1), String(describing: progress.count)))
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
