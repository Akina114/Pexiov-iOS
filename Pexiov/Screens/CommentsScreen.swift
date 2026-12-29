import SwiftUI
import PexiovCore

// MARK: - 完整评论页

@MainActor
final class CommentsFeedModel: ObservableObject {
    let novel: Bool
    let workId: Int64

    @Published var items: [WorkComment] = []
    @Published var loading = false
    @Published var loadingMore = false
    @Published var endReached = false
    @Published var error: String?
    @Published var replies: [Int64: [WorkComment]] = [:]
    @Published var replyHasNext: [Int64: Bool] = [:]
    @Published var replyLoading: Set<Int64> = []
    @Published var replyErrors: [Int64: String] = [:]
    @Published var loadMoreError: String?
    @Published var expandedReplies: Set<Int64> = []

    private var loaded = false
    private var nextOffset = 0
    private var replyNextPage: [Int64: Int] = [:]
    /// 请求代数：force 刷新时递增，丢弃旧 loadMore / loadReplies 的迟到结果。
    private var generation: UInt64 = 0

    init(novel: Bool, workId: Int64) {
        self.novel = novel
        self.workId = workId
    }

    func loadInitial(force: Bool = false) async {
        guard !loading, force || !loaded else { return }
        if force {
            generation &+= 1
            expandedReplies = []
            loadMoreError = nil
            loadingMore = false
            replyLoading.removeAll()
        }
        let token = generation
        loading = true
        error = nil
        defer {
            if token == generation { loading = false }
        }
        do {
            let page = try await CommentsService.shared.roots(novel: novel, id: workId, offset: 0, limit: 30)
            guard !Task.isCancelled, token == generation else { return }
            items = page.items
            nextOffset = page.items.count
            endReached = !page.hasNext
            loaded = true
            replies = [:]
            replyNextPage = [:]
            replyHasNext = [:]
            replyErrors = [:]
            loadMoreError = nil
            if force { CommentsChangeNotifier.shared.bump(novel: novel, workId: workId) }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, token == generation else { return }
            self.error = (error as? PixivWebError)?.message ?? ErrorText.of(error)
        }
    }

    func loadMore() async {
        guard !loading, !loadingMore, !endReached else { return }
        let token = generation
        loadingMore = true
        loadMoreError = nil
        defer {
            if token == generation { loadingMore = false }
        }
        do {
            let page = try await CommentsService.shared.roots(novel: novel, id: workId, offset: nextOffset, limit: 30)
            guard !Task.isCancelled, token == generation else { return }
            var seen = Set(items.map(\.id))
            let added = page.items.filter { seen.insert($0.id).inserted }
            items.append(contentsOf: added)
            nextOffset += page.items.count
            endReached = !page.hasNext || page.items.isEmpty
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, token == generation else { return }
            loadMoreError = (error as? PixivWebError)?.message ?? ErrorText.of(error)
        }
    }

    func toggleReplies(_ commentId: Int64) async {
        if replies[commentId] == nil {
            await loadReplies(commentId, reset: true)
        }
    }

    func loadReplies(_ commentId: Int64, reset: Bool) async {
        guard !replyLoading.contains(commentId) else { return }
        let token = generation
        replyLoading.insert(commentId)
        replyErrors[commentId] = nil
        defer {
            if token == generation { replyLoading.remove(commentId) }
        }
        let pageNumber = reset ? 1 : (replyNextPage[commentId] ?? 2)
        do {
            let page = try await CommentsService.shared.replies(novel: novel, commentId: commentId, page: pageNumber)
            guard !Task.isCancelled, token == generation else { return }
            var list = reset ? [] : (replies[commentId] ?? [])
            var seen = Set(list.map(\.id))
            list.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            replies[commentId] = list
            replyHasNext[commentId] = page.hasNext
            replyNextPage[commentId] = pageNumber + 1
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, token == generation else { return }
            replyErrors[commentId] = (error as? PixivWebError)?.message ?? ErrorText.of(error)
        }
    }
}

@MainActor
struct CommentsScreen: View {
    let route: CommentRoute

    @StateObject private var model: CommentsFeedModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var auth = AuthManager.shared
    @State private var scrollOffset: CGFloat = 0
    @State private var draft = ""
    @State private var replyTarget: WorkComment?
    @State private var sending = false
    @State private var sendError = ""
    @State private var sendNeedsLogin = false
    @State private var showStickers = false
    @State private var stampSeries: [StampSeries] = []
    @State private var stampSeriesLanguage: ResolvedLanguage?
    @State private var stampsLoading = false
    @State private var stampsTask: Task<Void, Never>?
    @State private var stampsError: String?
    @State private var stampsNeedLogin = false
    @State private var selectedStampSeries = 0
    @State private var pendingDelete: WorkComment?
    @State private var deleting = false
    @FocusState private var composerFocused: Bool

    init(route: CommentRoute) {
        self.route = route
        _model = StateObject(wrappedValue: CommentsFeedModel(novel: route.novel, workId: route.workId))
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 12) {
                        if model.loading && model.items.isEmpty {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 48)
                        } else if let error = model.error, model.items.isEmpty {
                            VStack(spacing: 10) {
                                StateCard(text: error)
                                FlatTextButton(text: L10n.commonRetry, primary: true) {
                                    Task { await model.loadInitial(force: true) }
                                }
                            }
                            .padding(.top, 24)
                        } else if model.items.isEmpty {
                            StateCard(text: L10n.commentNoCommentsYetWriteThe)
                                .padding(.top, 24)
                        } else {
                            ForEach(model.items) { comment in
                                commentThread(comment)
                            }
                            if model.loadingMore {
                                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12)
                            } else if let loadMoreError = model.loadMoreError {
                                VStack(spacing: 8) {
                                    Text(loadMoreError)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(colors.onSurfaceVariant)
                                        .multilineTextAlignment(.center)
                                    FlatTextButton(text: L10n.commonRetry) {
                                        Task { await model.loadMore() }
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                            } else if !model.endReached {
                                FlatTextButton(text: L10n.commentLoadMoreComments) {
                                    Task { await model.loadMore() }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                            } else {
                                Text(L10n.commentAllCommentsAreHere)
                                    .font(.system(size: 11))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                            }
                        }
                        Spacer().frame(height: 16)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                }
                .trackScrollOffset { scrollOffset = $0 }
                .safeAreaInset(edge: .bottom) {
                    composerBar
                }
                .onChange(of: model.items.count) { _, _ in
                    // 保持滚动位置自然，不强行跳转
                }

            DetailTopBar(
                title: L10n.commentComments3,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task {
            await model.loadInitial()
            if route.autoCompose {
                try? await Task.sleep(for: .milliseconds(320))
                guard !Task.isCancelled else { return }
                composerFocused = true
            }
        }
        .onChange(of: LanguageSettings.shared.resolved) { _, _ in
            stampsTask?.cancel()
            stampsTask = nil
            stampsLoading = false
            stampSeries = []
            stampSeriesLanguage = nil
            if showStickers {
                loadStampsIfNeeded(force: false)
            }
        }
        .onAppear {
            if showStickers {
                loadStampsIfNeeded()
            }
        }
        .onDisappear {
            stampsTask?.cancel()
            stampsTask = nil
            stampsLoading = false
        }
        .alert(
            L10n.commentDeleteThisComment,
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            )
        ) {
            Button(L10n.commonCancel, role: .cancel) { pendingDelete = nil }
            Button(deleting ? L10n.commentDeleting : L10n.commentDelete, role: .destructive) {
                if let target = pendingDelete {
                    pendingDelete = nil
                    deleteComment(target)
                }
            }
            .disabled(deleting)
        } message: {
            Text(L10n.commentDeletedItemsCannotBeRecovered)
        }
    }

    @ViewBuilder
    private func commentThread(_ comment: WorkComment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            CommentRowView(
                comment: comment,
                isReply: false,
                deleteDisabled: deleting,
                onOpenUser: { router.push(.user($0)) },
                onReply: {
                    replyTarget = comment
                    composerFocused = true
                },
                onDelete: { pendingDelete = comment }
            )
            if comment.hasReplies {
                Button {
                    Haptics.shared.impact(.light)
                    if model.expandedReplies.contains(comment.id) {
                        model.expandedReplies.remove(comment.id)
                    } else {
                        model.expandedReplies.insert(comment.id)
                        Task { await model.toggleReplies(comment.id) }
                    }
                } label: {
                    Text(model.expandedReplies.contains(comment.id)
                         ? L10n.commentHideReplies
                         : L10n.commentViewReplies)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(colors.primary)
                        .padding(.leading, 43)
                }
                .buttonStyle(.plain)
            }
            if model.expandedReplies.contains(comment.id) {
                let replies = model.replies[comment.id] ?? []
                VStack(alignment: .leading, spacing: 10) {
                    if replies.isEmpty {
                        if model.replyLoading.contains(comment.id) {
                            ProgressView().padding(.leading, 43)
                        } else if let error = model.replyErrors[comment.id] {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(error)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                FlatTextButton(text: L10n.commonRetry) {
                                    Task { await model.loadReplies(comment.id, reset: true) }
                                }
                            }
                            .padding(.leading, 43)
                        }
                    } else {
                        ForEach(replies) { reply in
                            CommentRowView(
                                comment: reply,
                                isReply: true,
                                deleteDisabled: deleting,
                                onOpenUser: { router.push(.user($0)) },
                                onReply: nil,
                                onDelete: { pendingDelete = reply }
                            )
                            .padding(.leading, 43)
                        }
                        if model.replyLoading.contains(comment.id) {
                            ProgressView().padding(.leading, 43)
                        } else if let error = model.replyErrors[comment.id] {
                            HStack(spacing: 8) {
                                Text(error)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                FlatTextButton(text: L10n.commonRetry) {
                                    Task { await model.loadReplies(comment.id, reset: false) }
                                }
                            }
                            .padding(.leading, 43)
                        } else if model.replyHasNext[comment.id] == true {
                            FlatTextButton(text: L10n.commentLoadMoreReplies) {
                                Task { await model.loadReplies(comment.id, reset: false) }
                            }
                            .padding(.leading, 43)
                        }
                    }
                }
                .padding(.vertical, 8)
                .padding(.trailing, 8)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(colors.surfaceVariant.opacity(0.28))
                )
                .padding(.leading, 43)
            }
            Rectangle()
                .fill(colors.dividerLine)
                .frame(height: 0.6)
        }
    }

    private var composerBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let target = replyTarget {
                HStack(spacing: 8) {
                    Text(L10n.commentReplyTo(target.displayName))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(colors.primary)
                    Spacer(minLength: 0)
                    Button(L10n.commentCancelReply) {
                        replyTarget = nil
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 4)
            }
            if !sendError.isEmpty {
                HStack(spacing: 8) {
                    Text(sendError)
                        .font(.system(size: 11.5))
                        .foregroundStyle(colors.error)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if sendNeedsLogin {
                        Button(L10n.commentGoToWebLogin) {
                            router.push(.login)
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(colors.primary)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
            }
            if showStickers {
                stickersPanel
            }
            if auth.isLoggedIn {
                HStack(spacing: 8) {
                    Button {
                        Haptics.shared.impact(.light)
                        showStickers.toggle()
                        if showStickers { loadStampsIfNeeded() }
                    } label: {
                        Image(systemName: showStickers ? "face.smiling.fill" : "face.smiling")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(colors.primary)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(colors.surfaceVariant))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.commentStamps)

                    TextField(
                        replyTarget == nil
                            ? L10n.commentWriteAComment
                            : L10n.commentReplyTo2(replyTarget?.displayName ?? ""),
                        text: $draft,
                        axis: .vertical
                    )
                    .lineLimit(1...4)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurface)
                    .focused($composerFocused)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(colors.surfaceVariant.opacity(0.55))
                    )
                    .onChange(of: draft) { _, newValue in
                        if newValue.count > CommentParsers.maxLength {
                            draft = String(newValue.prefix(CommentParsers.maxLength))
                        }
                        sendError = ""
                        sendNeedsLogin = false
                    }

                    Button {
                        sendText()
                    } label: {
                        Text(sending ? L10n.commentSending : L10n.commentSend)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(colors.onPrimary)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(
                                Capsule().fill(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending
                                               ? colors.onSurface.opacity(0.16)
                                               : colors.primary)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                }
            } else {
                HStack(spacing: 8) {
                    Text(L10n.commentLogInToPostComments)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                    Spacer(minLength: 0)
                    FlatTextButton(text: L10n.commonSignIn2) {
                        router.push(.login)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private var stickersPanel: some View {
        if stampsLoading && stampSeries.isEmpty {
            HStack(spacing: 8) {
                ProgressView()
                Text(L10n.commentLoadingStamps)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            .padding(.vertical, 8)
        } else if let error = stampsError, stampSeries.isEmpty {
            HStack(spacing: 8) {
                Text(error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if stampsNeedLogin {
                    Button(L10n.commentGoToWebLogin) {
                        router.push(.login)
                    }
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(colors.primary)
                    .buttonStyle(.plain)
                } else {
                    FlatTextButton(text: L10n.commonRetry) {
                        loadStampsIfNeeded(force: true)
                    }
                }
            }
            .padding(.vertical, 8)
        } else if !stampSeries.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(stampSeries.enumerated()), id: \.offset) { index, series in
                            Button {
                                selectedStampSeries = index
                            } label: {
                                Text(series.name)
                                    .font(.system(size: 11.5, weight: index == selectedStampSeries ? .semibold : .regular))
                                    .foregroundStyle(index == selectedStampSeries ? colors.onPrimary : colors.onSurface)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(index == selectedStampSeries ? colors.primary : colors.surfaceVariant))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                let series = stampSeries[min(selectedStampSeries, stampSeries.count - 1)]
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                        ForEach(series.stamps, id: \.self) { stamp in
                            Button {
                                sendStamp(stamp)
                            } label: {
                                if let stampURL = CommentParsers.stampURL(stamp) {
                                    RemoteImage(url: stampURL, contentMode: .fit, maxPixel: 180) {
                                        ProgressView().scaleEffect(0.5)
                                    }
                                    .frame(height: 46)
                                } else {
                                    Color.clear.frame(height: 46)
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(sending)
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 178)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(colors.surfaceVariant.opacity(0.30))
            )
        }
    }

    private func loadStampsIfNeeded(force: Bool = false) {
        let currentLanguage = LanguageSettings.shared.resolved
        let needsReload = force || stampSeries.isEmpty || stampSeriesLanguage != currentLanguage
        guard !stampsLoading, needsReload else { return }
        stampsLoading = true
        stampsError = nil
        stampsNeedLogin = false
        stampsTask?.cancel()
        stampsTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    stampsLoading = false
                    stampsTask = nil
                }
            }
            do {
                let list = try await CommentsService.shared.stampSeries(force: force)
                guard !Task.isCancelled else { return }
                guard LanguageSettings.shared.resolved == currentLanguage else { return }
                stampSeries = list
                stampSeriesLanguage = currentLanguage
                selectedStampSeries = min(selectedStampSeries, max(list.count - 1, 0))
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                if let webError = error as? PixivWebError {
                    stampsError = webError.message
                    stampsNeedLogin = webError.needLogin
                } else {
                    stampsError = ErrorText.of(error)
                }
            }
        }
    }

    private func sendText() {
        guard !sending, auth.isLoggedIn else { return }
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        guard body.count <= CommentParsers.maxLength else {
            sendError = L10n.commentCommentsCanBeAtMost(CommentParsers.maxLength)
            return
        }
        let parent = replyTarget?.id
        sending = true
        sendError = ""
        sendNeedsLogin = false
        Task { @MainActor in
            defer { sending = false }
            do {
                try await CommentsService.shared.postText(novel: route.novel, id: route.workId, text: body, parentId: parent)
                guard !Task.isCancelled else { return }
                draft = ""
                replyTarget = nil
                showStickers = false
                Haptics.shared.success()
                await model.loadInitial(force: true)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                handleActionError(error)
            }
        }
    }

    private func sendStamp(_ stampId: String) {
        guard !sending, auth.isLoggedIn else { return }
        let parent = replyTarget?.id
        sending = true
        sendError = ""
        sendNeedsLogin = false
        Task { @MainActor in
            defer { sending = false }
            do {
                try await CommentsService.shared.postStamp(novel: route.novel, id: route.workId, stampId: stampId, parentId: parent)
                guard !Task.isCancelled else { return }
                replyTarget = nil
                showStickers = false
                Haptics.shared.success()
                await model.loadInitial(force: true)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                handleActionError(error)
            }
        }
    }

    private func deleteComment(_ comment: WorkComment) {
        guard !deleting else { return }
        deleting = true
        Task { @MainActor in
            defer { deleting = false }
            do {
                try await CommentsService.shared.delete(novel: route.novel, workId: route.workId, commentId: comment.id)
                guard !Task.isCancelled else { return }
                Haptics.shared.success()
                await model.loadInitial(force: true)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                handleActionError(error)
            }
        }
    }

    private func handleActionError(_ error: Error) {
        if let webError = error as? PixivWebError {
            sendError = webError.message
            sendNeedsLogin = webError.needLogin
        } else {
            sendError = ErrorText.of(error)
            sendNeedsLogin = false
        }
    }
}
