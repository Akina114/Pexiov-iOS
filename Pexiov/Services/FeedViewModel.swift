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
    /// 0 关注者 / 1 追更列表 / 2 好P友 / 3 最新。
    @Published private(set) var tab = 0
    @Published private(set) var mypixivTab = 0
    @Published private(set) var newTab = 0

    @Published private(set) var mypixivWorks: [Illust] = []
    @Published private(set) var mypixivWorksLoading = false
    @Published private(set) var mypixivWorksLoadingMore = false
    @Published private(set) var mypixivWorksEnd = false
    @Published private(set) var mypixivWorksLoaded = false
    @Published private(set) var mypixivNovels: [Novel] = []
    @Published private(set) var mypixivNovelsLoading = false
    @Published private(set) var mypixivNovelsLoadingMore = false
    @Published private(set) var mypixivNovelsEnd = false
    @Published private(set) var mypixivNovelsLoaded = false

    @Published private(set) var newWorks: [Illust] = []
    @Published private(set) var newWorksLoading = false
    @Published private(set) var newWorksLoadingMore = false
    @Published private(set) var newWorksEnd = false
    @Published private(set) var newWorksLoaded = false
    @Published private(set) var newNovels: [Novel] = []
    @Published private(set) var newNovelsLoading = false
    @Published private(set) var newNovelsLoadingMore = false
    @Published private(set) var newNovelsEnd = false
    @Published private(set) var newNovelsLoaded = false

    private var mypixivWorksNext: String?
    private var mypixivNovelsNext: String?
    private var mypixivWorksJob: Task<Void, Never>?
    private var mypixivNovelsJob: Task<Void, Never>?
    private var newWorksJob: Task<Void, Never>?
    private var newNovelsJob: Task<Void, Never>?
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
        mypixivWorksJob?.cancel()
        mypixivNovelsJob?.cancel()
        newWorksJob?.cancel()
        newNovelsJob?.cancel()
        page = nil
        failedOffset = nil
        refreshing = false
        loadingMore = false
        manualMore = false
        tab = 0
        mypixivTab = 0
        newTab = 0
        mypixivWorks = []
        mypixivWorksNext = nil
        mypixivWorksLoading = false
        mypixivWorksLoadingMore = false
        mypixivWorksEnd = false
        mypixivWorksLoaded = false
        mypixivNovels = []
        mypixivNovelsNext = nil
        mypixivNovelsLoading = false
        mypixivNovelsLoadingMore = false
        mypixivNovelsEnd = false
        mypixivNovelsLoaded = false
        newWorks = []
        newWorksLoading = false
        newWorksLoadingMore = false
        newWorksEnd = false
        newWorksLoaded = false
        newNovels = []
        newNovelsLoading = false
        newNovelsLoadingMore = false
        newNovelsEnd = false
        newNovelsLoaded = false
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
        case 2: ensureMypixivLoaded()
        case 3: ensureNewLoaded()
        default: break
        }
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
            await refreshAsync()
        case 2:
            if mypixivTab == 0 {
                mypixivWorksLoaded = false
                mypixivWorksEnd = false
                mypixivWorksNext = nil
                await loadMypixivWorks(reset: true)
            } else {
                mypixivNovelsLoaded = false
                mypixivNovelsEnd = false
                mypixivNovelsNext = nil
                await loadMypixivNovels(reset: true)
            }
        case 3:
            if newTab == 0 {
                await loadNewWorks(refresh: true)
            } else {
                await loadNewNovels(refresh: true)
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

    private func loadMypixivWorks(reset: Bool) async {
        let account = owner
        guard account > 0 else { return }
        if reset {
            mypixivWorksJob?.cancel()
            mypixivWorksNext = nil
            mypixivWorksEnd = false
            mypixivWorksLoading = true
        } else {
            mypixivWorksLoadingMore = true
        }
        let cursor = reset ? nil : mypixivWorksNext
        do {
            let batch = try await PixivRepository.shared.mypixivIllusts(nextUrl: cursor)
            guard owner == account else {
                mypixivWorksLoading = false
                mypixivWorksLoadingMore = false
                return
            }
            if reset {
                mypixivWorks = batch.items
            } else {
                var seen = Set(mypixivWorks.map(\.id))
                mypixivWorks.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
            }
            mypixivWorksLoaded = true
            mypixivWorksNext = batch.nextUrl
            if batch.nextUrl == nil { mypixivWorksEnd = true }
        } catch {
            if reset { mypixivWorksEnd = true }
        }
        mypixivWorksLoading = false
        mypixivWorksLoadingMore = false
    }

    private func loadMypixivNovels(reset: Bool) async {
        let account = owner
        guard account > 0 else { return }
        if reset {
            mypixivNovelsJob?.cancel()
            mypixivNovelsNext = nil
            mypixivNovelsEnd = false
            mypixivNovelsLoading = true
        } else {
            mypixivNovelsLoadingMore = true
        }
        let cursor = reset ? nil : mypixivNovelsNext
        do {
            let batch = try await PixivRepository.shared.mypixivNovels(nextUrl: cursor)
            guard owner == account else {
                mypixivNovelsLoading = false
                mypixivNovelsLoadingMore = false
                return
            }
            if reset {
                mypixivNovels = batch.items
            } else {
                var seen = Set(mypixivNovels.map(\.id))
                mypixivNovels.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
            }
            mypixivNovelsLoaded = true
            mypixivNovelsNext = batch.nextUrl
            if batch.nextUrl == nil { mypixivNovelsEnd = true }
        } catch {
            if reset { mypixivNovelsEnd = true }
        }
        mypixivNovelsLoading = false
        mypixivNovelsLoadingMore = false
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
            illustCursor = nil
            mangaCursor = nil
            illustDone = false
            mangaDone = false
            newWorks = []
            newWorksEnd = false
            newWorksLoading = true
        } else {
            newWorksLoadingMore = true
        }
        let illustId = refresh ? nil : illustCursor
        let mangaId = refresh ? nil : mangaCursor
        async let illustBatch = illustDone
            ? RecommendBatch(items: [], nextUrl: nil)
            : (try? await PixivRepository.shared.newIllusts(contentType: "illust", maxId: illustId)) ?? RecommendBatch(items: [], nextUrl: nil)
        async let mangaBatch = mangaDone
            ? RecommendBatch(items: [], nextUrl: nil)
            : (try? await PixivRepository.shared.newIllusts(contentType: "manga", maxId: mangaId)) ?? RecommendBatch(items: [], nextUrl: nil)
        let (illusts, mangas) = await (illustBatch, mangaBatch)
        guard owner == account else {
            newWorksLoading = false
            newWorksLoadingMore = false
            return
        }
        if illusts.items.isEmpty {
            illustDone = true
        } else {
            illustCursor = illusts.items.map(\.id).min()
        }
        if mangas.items.isEmpty {
            mangaDone = true
        } else {
            mangaCursor = mangas.items.map(\.id).min()
        }
        var seen = Set(newWorks.map(\.id))
        let incoming = (illusts.items + mangas.items).sorted { $0.id > $1.id }
        newWorks.append(contentsOf: incoming.filter { seen.insert($0.id).inserted })
        newWorksLoaded = true
        if illustDone && mangaDone { newWorksEnd = true }
        newWorksLoading = false
        newWorksLoadingMore = false
    }

    private func loadNewNovels(refresh: Bool) async {
        let account = owner
        guard account > 0 else { return }
        if refresh {
            novelCursor = nil
            newNovels = []
            newNovelsEnd = false
            newNovelsLoading = true
        } else {
            newNovelsLoadingMore = true
        }
        do {
            let batch = try await PixivRepository.shared.newNovels(maxId: refresh ? nil : novelCursor)
            guard owner == account else {
                newNovelsLoading = false
                newNovelsLoadingMore = false
                return
            }
            var seen = Set(newNovels.map(\.id))
            newNovels.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
            novelCursor = batch.items.map(\.id).min()
            if batch.items.isEmpty || (batch.nextUrl == nil && batch.items.count < 20) {
                newNovelsEnd = true
            }
        } catch {
            newNovelsEnd = true
        }
        newNovelsLoaded = true
        newNovelsLoading = false
        newNovelsLoadingMore = false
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
