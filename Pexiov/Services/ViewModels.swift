import Combine
import Foundation
import PexiovCore

/// 推荐页数据持有者（对应原版 `RecommendViewModel.kt`）。
/// 跨 tab 切换存活；只有登录态变化或用户主动下拉刷新才重新拉首屏。
@MainActor
final class RecommendViewModel: ObservableObject {
    @Published private(set) var items: [Illust] = []
    @Published private(set) var loading = false
    @Published private(set) var refreshing = false
    @Published private(set) var loadingMore = false
    @Published private(set) var endReached = false
    @Published private(set) var error: String?
    @Published private(set) var loaded = false
    /// 推荐页顶部的 pixivision 特辑卡片（抓首页 HTML，取前若干条）。
    @Published private(set) var pixivision: [PixivisionItem] = []

    private var nextUrl: String?
    private var loadTask: Task<Void, Never>?
    private var moreTask: Task<Void, Never>?
    private var pixivisionTask: Task<Void, Never>?
    private let repository: PixivRepository

    init(repository: PixivRepository = .shared) {
        self.repository = repository
    }

    /// 首屏加载：已加载过就直接复用，切 tab / 从二级页回来不再重复请求。
    func ensureLoaded() {
        if !AuthManager.shared.isLoggedIn || loaded || loading { return }
        load()
    }

    /// 用户主动下拉刷新。
    func refresh() {
        if !AuthManager.shared.isLoggedIn || loading || refreshing { return }
        load(isRefresh: true)
    }

    /// 下拉刷新：等首屏请求结束（SwiftUI refreshable 需要 async）。
    func refreshAsync() async {
        if !AuthManager.shared.isLoggedIn || loading || refreshing { return }
        load(isRefresh: true)
        await loadTask?.value
    }

    func load(isRefresh: Bool = false) {
        if !AuthManager.shared.isLoggedIn { return }
        loadTask?.cancel()
        moreTask?.cancel()
        pixivisionTask?.cancel()
        error = nil
        loadingMore = false
        nextUrl = nil
        endReached = false
        if isRefresh {
            refreshing = true
        } else {
            loading = true
        }
        // 特辑卡片单独拉：它挂了不影响推荐列表
        pixivisionTask = Task { [weak self] in
            let items = await PixivisionService.shared.list(limit: 10)
            guard !Task.isCancelled else { return }
            self?.pixivision = items
        }
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let batch = try await self.repository.recommended(nextUrl: nil)
                guard !Task.isCancelled else { return }
                self.items = batch.items
                self.nextUrl = batch.nextUrl
                self.endReached = batch.nextUrl == nil
                self.loaded = true
            } catch {
                if self.items.isEmpty {
                    self.error = ErrorText.of(error)
                }
            }
            self.loading = false
            self.refreshing = false
        }
    }

    /// 触底续接：带上一批的 next_url 拉下一页，按 id 去重追加；失败保持游标可再触发。
    func loadMore() {
        guard let cursor = nextUrl else { return }
        if !AuthManager.shared.isLoggedIn || loading || refreshing || loadingMore { return }
        if endReached || cursor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        loadingMore = true
        moreTask = Task { [weak self] in
            guard let self else { return }
            do {
                let batch = try await self.repository.recommended(nextUrl: cursor)
                guard !Task.isCancelled else { return }
                var seen = Set(self.items.map(\.id))
                let base = self.items.count
                // 序号跨页续编，不按每页从 1 重排
                let appended = batch.items
                    .filter { seen.insert($0.id).inserted }
                    .enumerated()
                    .map { index, illust -> Illust in
                        var copy = illust
                        copy.rank = base + index + 1
                        return copy
                    }
                self.items.append(contentsOf: appended)
                self.nextUrl = batch.nextUrl
                if batch.nextUrl == nil {
                    self.endReached = true
                }
            } catch {
                // 失败静默保留游标
            }
            self.loadingMore = false
        }
    }

    /// 登出：清掉账号推荐，重新登录后重新拉一次。
    func clear() {
        loadTask?.cancel()
        moreTask?.cancel()
        pixivisionTask?.cancel()
        items = []
        nextUrl = nil
        error = nil
        loaded = false
        loading = false
        refreshing = false
        loadingMore = false
        endReached = false
    }
}

/// 排行页数据持有者（对应原版 `RankingViewModel.kt`）。
@MainActor
final class RankingViewModel: ObservableObject {
    @Published private(set) var mode: RankingMode = .daily
    /// nil = 最新一期；否则 YYYYMMDD。
    @Published private(set) var date: String?
    @Published private(set) var items: [Illust] = []
    @Published private(set) var isLoading = false
    @Published private(set) var error: String?
    /// 切模式 / 切日期后需要把列表滚回顶部（列表消费一次后清除）。
    @Published private(set) var pendingScrollReset = false

    private var job: Task<Void, Never>?
    private let repository: PixivRepository

    init(repository: PixivRepository = .shared) {
        self.repository = repository
        refresh()
    }

    func consumeScrollReset() {
        pendingScrollReset = false
    }

    func selectMode(_ mode: RankingMode) {
        if mode == self.mode { return }
        self.mode = mode
        pendingScrollReset = true
        refresh()
    }

    func selectDate(_ date: String?) {
        if date == self.date { return }
        self.date = date
        pendingScrollReset = true
        refresh()
    }

    func refresh() {
        job?.cancel()
        let mode = self.mode
        let date = self.date
        job = Task { [weak self] in
            guard let self else { return }
            self.isLoading = true
            self.error = nil
            do {
                let list: [Illust]
                if mode.r18 {
                    list = try await self.repository.rankingR18(mode: mode, page: 1, date: date)
                } else {
                    list = try await self.repository.ranking(mode: mode, page: 1, date: date)
                }
                guard !Task.isCancelled else { return }
                self.items = list
            } catch {
                guard !Task.isCancelled else { return }
                self.error = ErrorText.of(error)
            }
            guard !Task.isCancelled else { return }
            self.isLoading = false
        }
    }
}
