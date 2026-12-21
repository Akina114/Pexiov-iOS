import Foundation
import PexiovCore

/// 动态页数据持有者（对应原版 `ui/FeedViewModel.kt`）：
/// 离开动态页后仍然监听登出 / 换号，切换时销毁旧账号的列表、游标与请求。
@MainActor
final class FeedViewModel: ObservableObject {
    @Published private(set) var owner: Int64 = 0
    @Published private(set) var page: FeedPage?
    @Published private(set) var refreshing = false
    @Published private(set) var loadingMore = false
    @Published private(set) var failedOffset: Int?
    @Published private(set) var manualMore = false

    private var requestTask: Task<Void, Never>?
    private var requestID = UUID()
    private var active = false

    private var currentOwner: Int64 {
        let auth = AuthManager.shared
        return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
    }

    func setOwner(_ newOwner: Int64) {
        guard newOwner != owner else { return }
        requestTask?.cancel()
        requestTask = nil
        active = false
        page = nil
        failedOffset = nil
        refreshing = false
        loadingMore = false
        manualMore = false
        owner = newOwner
    }

    func ensureLoaded() {
        guard owner > 0, !active, page == nil, failedOffset == nil else { return }
        load(offset: 0)
    }

    func refresh() {
        guard !refreshing else { return }
        load(offset: 0)
    }

    func refreshAsync() async {
        guard !refreshing else { return }
        load(offset: 0)
        await requestTask?.value
    }

    func loadMore() {
        guard !active, failedOffset == nil, let next = page?.nextOffset else { return }
        load(offset: next)
    }

    func retry() {
        guard let offset = failedOffset else { return }
        load(offset: offset)
    }

    private func load(offset: Int) {
        let account = owner
        guard account > 0, account == currentOwner else { return }
        requestTask?.cancel()
        failedOffset = nil
        refreshing = offset == 0 && page != nil
        loadingMore = offset > 0
        let id = UUID()
        requestID = id
        active = true
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await FollowService.shared.feed(account: account, offset: offset)
                try Task.checkCancellation()
                guard self.owner == account else { return }
                if offset == 0 {
                    self.page = result
                    self.manualMore = false
                } else if let previous = self.page {
                    let previousCount = previous.entries.count
                    let merged = previous.append(result)
                    let added = merged.entries.dropFirst(previousCount)
                    self.manualMore = !added.contains { ContentFilter.visible($0.work) }
                    self.page = merged
                }
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled, self.owner == account, account == self.currentOwner {
                    self.failedOffset = offset
                }
            }
            if self.requestID == id {
                self.refreshing = false
                self.loadingMore = false
                self.active = false
            }
        }
        requestTask = task
    }
}
