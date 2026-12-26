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
    @Published private(set) var loadError: String?
    @Published private(set) var manualMore = false
    /// 0 关注者 / 1 追更列表 / 2 好P友 / 3 最新。
    @Published private(set) var tab = 0
    @Published private(set) var followTab = 0
    @Published private(set) var mypixivTab = 0
    @Published private(set) var newTab = 0

    @Published private(set) var followNovels: [Novel] = []
    @Published private(set) var followNovelsLoading = false
    @Published private(set) var followNovelsLoadingMore = false
    @Published private(set) var followNovelsEnd = false
    @Published private(set) var followNovelsLoaded = false
    @Published private(set) var followNovelsError: String?

    @Published private(set) var cloudWatch: [CloudWatchSeries] = []
    @Published private(set) var cloudWatchLoaded = false
    @Published private(set) var cloudWatchLoading = false
    @Published private(set) var cloudWatchError: String?

    @Published private(set) var mypixivWorks: [Illust] = []
    @Published private(set) var mypixivWorksLoading = false
    @Published private(set) var mypixivWorksLoadingMore = false
    @Published private(set) var mypixivWorksEnd = false
    @Published private(set) var mypixivWorksLoaded = false
    @Published private(set) var mypixivWorksError: String?
    @Published private(set) var mypixivNovels: [Novel] = []
    @Published private(set) var mypixivNovelsLoading = false
    @Published private(set) var mypixivNovelsLoadingMore = false
    @Published private(set) var mypixivNovelsEnd = false
    @Published private(set) var mypixivNovelsLoaded = false
    @Published private(set) var mypixivNovelsError: String?

    @Published private(set) var newWorks: [Illust] = []
    @Published private(set) var newWorksLoading = false
    @Published private(set) var newWorksLoadingMore = false
    @Published private(set) var newWorksEnd = false
    @Published private(set) var newWorksLoaded = false
    @Published private(set) var newWorksError: String?
    @Published private(set) var newNovels: [Novel] = []
    @Published private(set) var newNovelsLoading = false
    @Published private(set) var newNovelsLoadingMore = false
    @Published private(set) var newNovelsEnd = false
    @Published private(set) var newNovelsLoaded = false
    @Published private(set) var newNovelsError: String?

    /// 测试注入加载桩；生产为 nil，走 `PixivRepository.shared`。
    var cloudWatchLoader: (@Sendable () async throws -> [CloudWatchSeries])?
    var mypixivWorksLoader: (@Sendable (String?) async throws -> RecommendBatch)?
    var mypixivNovelsLoader: (@Sendable (String?) async throws -> NovelBatch)?
    var newIllustsLoader: (@Sendable (String, Int64?) async throws -> RecommendBatch)?
    var newNovelsLoader: (@Sendable (Int64?) async throws -> NovelBatch)?

    private var followNovelsNext: String?
    private var followNovelsJob: Task<Void, Never>?
    private var followNovelsGeneration: UInt64 = 0
    private var cloudWatchJob: Task<Void, Never>?
    private var cloudWatchGeneration: UInt64 = 0
    private var mypixivWorksNext: String?
    private var mypixivNovelsNext: String?
    private var mypixivWorksJob: Task<Void, Never>?
    private var mypixivWorksGeneration: UInt64 = 0
    private var mypixivNovelsJob: Task<Void, Never>?
    private var mypixivNovelsGeneration: UInt64 = 0
    private var newWorksJob: Task<Void, Never>?
    private var newWorksGeneration: UInt64 = 0
    private var newNovelsJob: Task<Void, Never>?
    private var newNovelsGeneration: UInt64 = 0
    private var illustCursor: Int64?
    private var mangaCursor: Int64?
    private var illustDone = false
    private var mangaDone = false
    private var novelCursor: Int64?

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
        followNovelsJob?.cancel()
        followNovelsJob = nil
        cloudWatchJob?.cancel()
        cloudWatchJob = nil
        mypixivWorksJob?.cancel()
        mypixivWorksJob = nil
        mypixivNovelsJob?.cancel()
        mypixivNovelsJob = nil
        newWorksJob?.cancel()
        newWorksJob = nil
        newNovelsJob?.cancel()
        newNovelsJob = nil
        page = nil
        failedOffset = nil
        loadError = nil
        refreshing = false
        loadingMore = false
        manualMore = false
        tab = 0
        followTab = 0
        mypixivTab = 0
        newTab = 0
        followNovels = []
        followNovelsNext = nil
        followNovelsLoading = false
        followNovelsLoadingMore = false
        followNovelsEnd = false
        followNovelsLoaded = false
        followNovelsError = nil
        followNovelsGeneration &+= 1
        cloudWatch = []
        cloudWatchLoaded = false
        cloudWatchLoading = false
        cloudWatchError = nil
        cloudWatchGeneration &+= 1
        mypixivWorks = []
        mypixivWorksNext = nil
        mypixivWorksLoading = false
        mypixivWorksLoadingMore = false
        mypixivWorksEnd = false
        mypixivWorksLoaded = false
        mypixivWorksError = nil
        mypixivWorksGeneration &+= 1
        mypixivNovels = []
        mypixivNovelsNext = nil
        mypixivNovelsLoading = false
        mypixivNovelsLoadingMore = false
        mypixivNovelsEnd = false
        mypixivNovelsLoaded = false
        mypixivNovelsError = nil
        mypixivNovelsGeneration &+= 1
        newWorks = []
        newWorksLoading = false
        newWorksLoadingMore = false
        newWorksEnd = false
        newWorksLoaded = false
        newWorksError = nil
        newWorksGeneration &+= 1
        newNovels = []
        newNovelsLoading = false
        newNovelsLoadingMore = false
        newNovelsEnd = false
        newNovelsLoaded = false
        newNovelsError = nil
        newNovelsGeneration &+= 1
        illustCursor = nil
        mangaCursor = nil
        illustDone = false
        mangaDone = false
        novelCursor = nil
        owner = newOwner
    }

    func selectTab(_ index: Int) {
        tab = min(max(index, 0), 3)
        switch tab {
        case 1: ensureCloudWatchLoaded()
        case 2: ensureMypixivLoaded()
        case 3: ensureNewLoaded()
        default: break
        }
    }

    func selectFollowTab(_ index: Int) {
        followTab = min(max(index, 0), 1)
        if followTab == 1 { ensureFollowNovelsLoaded() }
    }

    func ensureFollowNovelsLoaded() {
        guard owner > 0, followTab == 1, !followNovelsLoaded, !followNovelsLoading else { return }
        Task { await loadFollowNovels(reset: true) }
    }

    func loadMoreFollowNovels() {
        guard owner > 0, followNovelsLoaded, !followNovelsLoading, !followNovelsLoadingMore,
              !followNovelsEnd, followNovelsNext != nil else { return }
        Task { await loadFollowNovels(reset: false) }
    }

    func refreshFollowNovelsAsync() async {
        await loadFollowNovels(reset: true)
    }

    private func loadFollowNovels(reset: Bool) async {
        let account = owner
        guard account > 0 else { return }
        if reset {
            followNovelsGeneration &+= 1
            followNovelsJob?.cancel()
            followNovelsNext = nil
            followNovelsEnd = false
            followNovelsLoading = true
            followNovelsLoadingMore = false
            followNovelsError = nil
        } else {
            followNovelsLoadingMore = true
            followNovelsError = nil
        }
        let generation = followNovelsGeneration
        let cursor = reset ? nil : followNovelsNext
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let batch = try await PixivRepository.shared.followNovels(nextUrl: cursor)
                guard !Task.isCancelled,
                      self.owner == account,
                      self.followNovelsGeneration == generation else { return }
                if reset {
                    self.followNovels = batch.items
                } else {
                    var seen = Set(self.followNovels.map(\.id))
                    self.followNovels.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
                }
                self.followNovelsLoaded = true
                self.followNovelsNext = batch.nextUrl
                self.followNovelsEnd = batch.nextUrl == nil
                self.followNovelsError = nil
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled,
                      self.owner == account,
                      self.followNovelsGeneration == generation else { return }
                self.followNovelsError = (error as? PixivWebError)?.message ?? ErrorText.of(error)
                // 真实失败不伪装成「到底」；保留已有结果，展示错误状态供重试。
            }
            guard self.owner == account, self.followNovelsGeneration == generation else { return }
            self.followNovelsLoading = false
            self.followNovelsLoadingMore = false
        }
        followNovelsJob = task
        await task.value
    }

    // MARK: - pixiv 云端追更

    func ensureCloudWatchLoaded() {
        guard owner > 0, !cloudWatchLoaded, !cloudWatchLoading else { return }
        Task { await loadCloudWatch() }
    }

    func refreshCloudWatchAsync() async {
        await loadCloudWatch()
    }

    private func loadCloudWatch() async {
        let account = owner
        guard account > 0 else { return }
        cloudWatchGeneration &+= 1
        let generation = cloudWatchGeneration
        cloudWatchJob?.cancel()
        cloudWatchLoading = true
        cloudWatchError = nil
        let loader = cloudWatchLoader
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let list: [CloudWatchSeries]
                if let loader {
                    list = try await loader()
                } else {
                    list = try await PixivRepository.shared.cloudWatchlist()
                }
                guard !Task.isCancelled,
                      self.owner == account,
                      self.cloudWatchGeneration == generation else { return }
                self.cloudWatch = list
                self.cloudWatchLoaded = true
                self.cloudWatchError = nil
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled,
                      self.owner == account,
                      self.cloudWatchGeneration == generation else { return }
                self.cloudWatchError = (error as? PixivWebError)?.message ?? ErrorText.of(error)
                self.cloudWatchLoaded = false
            }
            guard self.owner == account, self.cloudWatchGeneration == generation else { return }
            self.cloudWatchLoading = false
        }
        cloudWatchJob = task
        await task.value
    }

    func selectMypixivTab(_ index: Int) {
        mypixivTab = min(max(index, 0), 1)
        ensureMypixivLoaded()
    }

    func selectNewTab(_ index: Int) {
        newTab = min(max(index, 0), 1)
        ensureNewLoaded()
    }

    func refreshCurrentAsync() async {
        switch tab {
        case 0:
            if followTab == 1 {
                await refreshFollowNovelsAsync()
            } else {
                await refreshAsync()
            }
        case 2:
            if mypixivTab == 0 {
                await refreshMypixivWorksAsync()
            } else {
                await refreshMypixivNovelsAsync()
            }
        case 3:
            if newTab == 0 {
                await refreshNewWorksAsync()
            } else {
                await refreshNewNovelsAsync()
            }
        default:
            break
        }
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

    // MARK: - 好P友

    func ensureMypixivLoaded() {
        guard owner > 0 else { return }
        if mypixivTab == 0 {
            if !mypixivWorksLoaded, !mypixivWorksLoading {
                Task { await loadMypixivWorks(reset: true) }
            }
        } else if !mypixivNovelsLoaded, !mypixivNovelsLoading {
            Task { await loadMypixivNovels(reset: true) }
        }
    }

    func loadMoreMypixiv() {
        guard owner > 0 else { return }
        if mypixivTab == 0 {
            guard mypixivWorksLoaded, !mypixivWorksLoading, !mypixivWorksLoadingMore,
                  !mypixivWorksEnd, mypixivWorksNext != nil else { return }
            Task { await loadMypixivWorks(reset: false) }
        } else {
            guard mypixivNovelsLoaded, !mypixivNovelsLoading, !mypixivNovelsLoadingMore,
                  !mypixivNovelsEnd, mypixivNovelsNext != nil else { return }
            Task { await loadMypixivNovels(reset: false) }
        }
    }

    func refreshMypixivWorksAsync() async {
        await loadMypixivWorks(reset: true)
    }

    func refreshMypixivNovelsAsync() async {
        await loadMypixivNovels(reset: true)
    }

    func refreshNewWorksAsync() async {
        await loadNewWorks(refresh: true)
    }

    func refreshNewNovelsAsync() async {
        await loadNewNovels(refresh: true)
    }

    private func loadMypixivWorks(reset: Bool) async {
        let account = owner
        guard account > 0 else { return }
        if reset {
            mypixivWorksGeneration &+= 1
            mypixivWorksJob?.cancel()
            mypixivWorksNext = nil
            mypixivWorksEnd = false
            mypixivWorksLoading = true
            mypixivWorksLoadingMore = false
            mypixivWorksError = nil
        } else {
            mypixivWorksLoadingMore = true
            mypixivWorksError = nil
        }
        let generation = mypixivWorksGeneration
        let cursor = reset ? nil : mypixivWorksNext
        let loader = mypixivWorksLoader
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let batch: RecommendBatch
                if let loader {
                    batch = try await loader(cursor)
                } else {
                    batch = try await PixivRepository.shared.mypixivIllusts(nextUrl: cursor)
                }
                guard !Task.isCancelled,
                      self.owner == account,
                      self.mypixivWorksGeneration == generation else { return }
                if reset {
                    self.mypixivWorks = batch.items
                } else {
                    var seen = Set(self.mypixivWorks.map(\.id))
                    self.mypixivWorks.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
                }
                self.mypixivWorksLoaded = true
                self.mypixivWorksNext = batch.nextUrl
                self.mypixivWorksEnd = batch.nextUrl == nil
                self.mypixivWorksError = nil
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled,
                      self.owner == account,
                      self.mypixivWorksGeneration == generation else { return }
                self.mypixivWorksError = (error as? PixivWebError)?.message ?? ErrorText.of(error)
            }
            guard self.owner == account, self.mypixivWorksGeneration == generation else { return }
            self.mypixivWorksLoading = false
            self.mypixivWorksLoadingMore = false
        }
        mypixivWorksJob = task
        await task.value
    }

    private func loadMypixivNovels(reset: Bool) async {
        let account = owner
        guard account > 0 else { return }
        if reset {
            mypixivNovelsGeneration &+= 1
            mypixivNovelsJob?.cancel()
            mypixivNovelsNext = nil
            mypixivNovelsEnd = false
            mypixivNovelsLoading = true
            mypixivNovelsLoadingMore = false
            mypixivNovelsError = nil
        } else {
            mypixivNovelsLoadingMore = true
            mypixivNovelsError = nil
        }
        let generation = mypixivNovelsGeneration
        let cursor = reset ? nil : mypixivNovelsNext
        let loader = mypixivNovelsLoader
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let batch: NovelBatch
                if let loader {
                    batch = try await loader(cursor)
                } else {
                    batch = try await PixivRepository.shared.mypixivNovels(nextUrl: cursor)
                }
                guard !Task.isCancelled,
                      self.owner == account,
                      self.mypixivNovelsGeneration == generation else { return }
                if reset {
                    self.mypixivNovels = batch.items
                } else {
                    var seen = Set(self.mypixivNovels.map(\.id))
                    self.mypixivNovels.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
                }
                self.mypixivNovelsLoaded = true
                self.mypixivNovelsNext = batch.nextUrl
                self.mypixivNovelsEnd = batch.nextUrl == nil
                self.mypixivNovelsError = nil
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled,
                      self.owner == account,
                      self.mypixivNovelsGeneration == generation else { return }
                self.mypixivNovelsError = (error as? PixivWebError)?.message ?? ErrorText.of(error)
            }
            guard self.owner == account, self.mypixivNovelsGeneration == generation else { return }
            self.mypixivNovelsLoading = false
            self.mypixivNovelsLoadingMore = false
        }
        mypixivNovelsJob = task
        await task.value
    }

    // MARK: - 最新

    func ensureNewLoaded() {
        guard owner > 0 else { return }
        if newTab == 0 {
            if !newWorksLoaded, !newWorksLoading {
                Task { await loadNewWorks(refresh: true) }
            }
        } else if !newNovelsLoaded, !newNovelsLoading {
            Task { await loadNewNovels(refresh: true) }
        }
    }

    func loadMoreNew() {
        guard owner > 0 else { return }
        if newTab == 0 {
            guard newWorksLoaded, !newWorksLoading, !newWorksLoadingMore, !newWorksEnd else { return }
            Task { await loadNewWorks(refresh: false) }
        } else {
            guard newNovelsLoaded, !newNovelsLoading, !newNovelsLoadingMore, !newNovelsEnd else { return }
            Task { await loadNewNovels(refresh: false) }
        }
    }

    private func loadNewWorks(refresh: Bool) async {
        let account = owner
        guard account > 0 else { return }
        if refresh {
            newWorksGeneration &+= 1
            newWorksJob?.cancel()
            illustCursor = nil
            mangaCursor = nil
            illustDone = false
            mangaDone = false
            newWorksEnd = false
            newWorksLoading = true
            newWorksLoadingMore = false
            newWorksError = nil
        } else {
            newWorksLoadingMore = true
            newWorksError = nil
        }
        let generation = newWorksGeneration
        let illustId = refresh ? nil : illustCursor
        let mangaId = refresh ? nil : mangaCursor
        let fetchIllust = refresh || !illustDone
        let fetchManga = refresh || !mangaDone
        let loader = newIllustsLoader
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            async let illustResult: Result<RecommendBatch, Error>? = fetchIllust ? {
                do {
                    if let loader {
                        return .success(try await loader("illust", illustId))
                    }
                    return .success(try await PixivRepository.shared.newIllusts(contentType: "illust", maxId: illustId))
                } catch {
                    return .failure(error)
                }
            }() : nil
            async let mangaResult: Result<RecommendBatch, Error>? = fetchManga ? {
                do {
                    if let loader {
                        return .success(try await loader("manga", mangaId))
                    }
                    return .success(try await PixivRepository.shared.newIllusts(contentType: "manga", maxId: mangaId))
                } catch {
                    return .failure(error)
                }
            }() : nil
            let (iRes, mRes) = await (illustResult, mangaResult)
            guard !Task.isCancelled,
                  self.owner == account,
                  self.newWorksGeneration == generation else { return }

            var incoming: [Illust] = []
            var anySuccess = false
            var firstError: Error?

            if let iRes {
                switch iRes {
                case .success(let batch):
                    anySuccess = true
                    if batch.items.isEmpty {
                        self.illustDone = true
                    } else {
                        self.illustCursor = batch.items.map(\.id).min()
                        incoming.append(contentsOf: batch.items)
                    }
                case .failure(let error):
                    if !(error is CancellationError) {
                        firstError = firstError ?? error
                    }
                }
            }
            if let mRes {
                switch mRes {
                case .success(let batch):
                    anySuccess = true
                    if batch.items.isEmpty {
                        self.mangaDone = true
                    } else {
                        self.mangaCursor = batch.items.map(\.id).min()
                        incoming.append(contentsOf: batch.items)
                    }
                case .failure(let error):
                    if !(error is CancellationError) {
                        firstError = firstError ?? error
                    }
                }
            }

            if anySuccess {
                let sorted = incoming.sorted { $0.id > $1.id }
                if refresh {
                    var seen = Set<Int64>()
                    self.newWorks = sorted.filter { seen.insert($0.id).inserted }
                } else {
                    var seen = Set(self.newWorks.map(\.id))
                    self.newWorks.append(contentsOf: sorted.filter { seen.insert($0.id).inserted })
                }
                self.newWorksLoaded = true
                self.newWorksError = nil
                if self.illustDone && self.mangaDone { self.newWorksEnd = true }
            } else if let firstError {
                self.newWorksError = (firstError as? PixivWebError)?.message ?? ErrorText.of(firstError)
            }
            self.newWorksLoading = false
            self.newWorksLoadingMore = false
        }
        newWorksJob = task
        await task.value
    }

    private func loadNewNovels(refresh: Bool) async {
        let account = owner
        guard account > 0 else { return }
        if refresh {
            newNovelsGeneration &+= 1
            newNovelsJob?.cancel()
            novelCursor = nil
            newNovelsEnd = false
            newNovelsLoading = true
            newNovelsLoadingMore = false
            newNovelsError = nil
        } else {
            newNovelsLoadingMore = true
            newNovelsError = nil
        }
        let generation = newNovelsGeneration
        let cursor = refresh ? nil : novelCursor
        let loader = newNovelsLoader
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let batch: NovelBatch
                if let loader {
                    batch = try await loader(cursor)
                } else {
                    batch = try await PixivRepository.shared.newNovels(maxId: cursor)
                }
                guard !Task.isCancelled,
                      self.owner == account,
                      self.newNovelsGeneration == generation else { return }
                if refresh {
                    var seen = Set<Int64>()
                    self.newNovels = batch.items.filter { seen.insert($0.id).inserted }
                } else {
                    var seen = Set(self.newNovels.map(\.id))
                    self.newNovels.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
                }
                self.novelCursor = batch.items.map(\.id).min() ?? self.novelCursor
                self.newNovelsLoaded = true
                self.newNovelsError = nil
                if batch.items.isEmpty || (batch.nextUrl == nil && batch.items.count < 20) {
                    self.newNovelsEnd = true
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled,
                      self.owner == account,
                      self.newNovelsGeneration == generation else { return }
                self.newNovelsError = (error as? PixivWebError)?.message ?? ErrorText.of(error)
            }
            guard self.owner == account, self.newNovelsGeneration == generation else { return }
            self.newNovelsLoading = false
            self.newNovelsLoadingMore = false
        }
        newNovelsJob = task
        await task.value
    }

    private func load(offset: Int) {
        let account = owner
        guard account > 0, account == currentOwner else { return }
        requestTask?.cancel()
        failedOffset = nil
        loadError = nil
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
                self.loadError = nil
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
                    self.loadError = ErrorText.of(error)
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
