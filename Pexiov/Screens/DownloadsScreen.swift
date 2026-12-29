import SwiftUI
import PexiovCore

/// 下载队列（对应原版 `DownloadsScreen.kt`）：暂停/继续、失败重试、清除已完成。
@MainActor
struct DownloadsScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var queue = DownloadQueue.shared
    @State private var scrollOffset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    ScrollOffsetReporter()
                    summaryCard
                    if queue.state.pages.isEmpty {
                        StateCard(text: L10n.downloadYourDownloadQueueIsEmpty)
                            .padding(.top, 8)
                    } else {
                        NexioCard(cornerRadius: 20, padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(queue.state.pages.enumerated()), id: \.element.key) { index, page in
                                    pageRow(page)
                                    if index < queue.state.pages.count - 1 {
                                        Rectangle()
                                            .fill(colors.dividerLine)
                                            .frame(height: 0.6)
                                            .padding(.horizontal, 14)
                                    }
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
                title: L10n.commonDownloadQueue,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }

    private var summaryCard: some View {
        NexioCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.downloadWaitingSavedFailed(String(describing: queue.waitingCount), String(describing: queue.savedCount), String(describing: queue.failedCount)))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(colors.onSurface)
                Text(L10n.downloadFilesAreStoredInFiles)
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                if let error = queue.errorMessage {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.error)
                }
                HStack(spacing: 8) {
                    FlatTextButton(
                        text: queue.state.paused ? L10n.downloadResumeDownloads : L10n.downloadPauseDownloads,
                        enabled: queue.waitingCount > 0 || queue.activeKey != nil
                    ) {
                        queue.setPaused(!queue.state.paused)
                    }
                    if queue.failedCount > 0 {
                        FlatTextButton(text: L10n.downloadRetryFailed) {
                            queue.retry()
                        }
                    }
                    if queue.savedCount > 0 {
                        FlatTextButton(text: L10n.downloadClearCompleted) {
                            queue.clearCompleted()
                        }
                    }
                }
            }
        }
    }

    private func pageRow(_ page: DownloadPage) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(page.title.isEmpty ? "PID \(page.id)" : page.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                Text(L10n.commonPage(String(describing: page.index + 1)) + (page.dir.isEmpty ? "" : " · \(page.dir)"))
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .lineLimit(1)
                if let failure = page.localizedFailure {
                    Text(L10n.downloadDownloadFailed2(String(describing: failure)))
                        .font(.system(size: 11))
                        .foregroundStyle(colors.error)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if queue.activeKey == page.key {
                    ProgressView()
                    Text(L10n.downloadDownloading)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                } else if page.saved {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(colors.primary)
                    Text(L10n.downloadSaved)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(colors.primary)
                } else if page.failure != nil {
                    FlatTextButton(text: L10n.commonRetry) {
                        queue.retry(key: page.key)
                    }
                } else {
                    Text(queue.state.paused ? L10n.downloadPaused : L10n.downloadWaiting)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
                FlatTextButton(text: removeLabel(page)) {
                    Haptics.shared.impact(.light)
                    queue.remove(key: page.key)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func removeLabel(_ page: DownloadPage) -> String {
        if page.saved { return L10n.downloadRemoveRecord }
        if page.failure != nil { return L10n.downloadRemove }
        return L10n.downloadCancelDownload
    }
}
