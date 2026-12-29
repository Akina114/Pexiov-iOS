import SwiftUI
import PexiovCore

/// 评论数据变化通知：内嵌评论区与完整评论页共用，发评论/删除后刷新内嵌摘要。
@MainActor
final class CommentsChangeNotifier: ObservableObject {
    static let shared = CommentsChangeNotifier()
    @Published private(set) var version = 0
    private var versions: [String: Int] = [:]

    private init() {}

    func versionFor(novel: Bool, workId: Int64) -> Int {
        versions[Self.key(novel: novel, workId: workId)] ?? 0
    }

    func bump(novel: Bool, workId: Int64) {
        let key = Self.key(novel: novel, workId: workId)
        versions[key, default: 0] += 1
        version &+= 1
    }

    private static func key(novel: Bool, workId: Int64) -> String {
        "\(novel ? "novel" : "illust"):\(workId)"
    }
}

@MainActor
struct CommentRoute: Hashable {
    let workId: Int64
    let novel: Bool
    let title: String
    var autoCompose: Bool = false
}

// MARK: - 内嵌评论区（详情页）

@MainActor
struct InlineCommentsView: View {
    let novel: Bool
    let workId: Int64
    let workTitle: String

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var changes = CommentsChangeNotifier.shared
    @State private var items: [WorkComment] = []
    @State private var hasNext = false
    @State private var loading = false
    @State private var loaded = false
    @State private var error: String?
    @State private var expandedOverride: Bool?

    private var expanded: Bool {
        expandedOverride ?? !settings.detailCommentsCollapsed
    }

    private var summary: String {
        if loading && items.isEmpty { return L10n.commentLoadingComments }
        if let error, items.isEmpty { return error }
        if items.isEmpty { return L10n.commentNoCommentsYet }
        return hasNext
            ? L10n.commentComments2(String(describing: items.count))
            : L10n.commentComments(items.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.shared.impact(.light)
                expandedOverride = !expanded
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(colors.primary)
                    Text(L10n.commentComments3)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                    Spacer(minLength: 0)
                    Text(expanded ? L10n.commentHideComments : summary)
                        .font(.system(size: 11.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(colors.surfaceVariant.opacity(0.38))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                if loading && items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12)
                } else if let error, items.isEmpty {
                    VStack(spacing: 8) {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                        FlatTextButton(text: L10n.commonRetry) {
                            Task { await load(force: true) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                } else if items.isEmpty && loaded {
                    Text(L10n.commentNoCommentsYetWriteThe)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(items.prefix(3)) { comment in
                            CommentRowView(
                                comment: comment,
                                isReply: false,
                                onOpenUser: { router.push(.user($0)) }
                            )
                        }
                    }
                }
                HStack(spacing: 10) {
                    FlatTextButton(text: L10n.commentAddComment, fullWidth: true) {
                        openFull(autoCompose: true)
                    }
                    FlatTextButton(text: L10n.commentViewAllComments, primary: true, fullWidth: true) {
                        openFull(autoCompose: false)
                    }
                }
            }
        }
        .task(id: "\(workId)-\(changes.versionFor(novel: novel, workId: workId))") {
            await load(force: loaded)
        }
    }

    private func openFull(autoCompose: Bool) {
        router.push(.comments(CommentRoute(
            workId: workId,
            novel: novel,
            title: workTitle,
            autoCompose: autoCompose
        )))
    }

    private func load(force: Bool) async {
        guard !loading, !loaded || force else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let page = try await CommentsService.shared.roots(novel: novel, id: workId, offset: 0, limit: 3)
            guard !Task.isCancelled else { return }
            items = page.items
            hasNext = page.hasNext
            loaded = true
        } catch {
            guard !Task.isCancelled else { return }
            self.error = (error as? PixivWebError)?.message ?? ErrorText.of(error)
        }
    }
}
