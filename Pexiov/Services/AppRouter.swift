import SwiftUI
import PexiovCore

/// 看图 / 漫画阅读参数：一页或多页，startIndex 为打开的起始页，aspectRatio 供竖读占位。
struct ViewerSpec: Hashable {
    let urls: [String]
    let startIndex: Int
    let aspectRatio: CGFloat
    let thumbs: [String]
    let illustId: Int64
    /// 详情主图 → 看图的原生 zoom 转场来源 ID（nil 时走默认 push）。
    var zoomSourceID: String? = nil
    /// 漫画阅读页可开启 AI 气泡翻译 / 嵌字。
    var isManga: Bool = false
    /// 从漫画详情页「翻译」按钮进入时自动打开译文。
    var autoTranslate: Bool = false
}

/// 详情页路由：附带卡片 zoom 转场的来源 ID（按来源上下文 + 作品 id 生成，避免跨列表重名）。
struct DetailRoute: Hashable {
    let illust: Illust
    var zoomSourceID: String? = nil
    /// 从私密收藏等入口进入时不写入浏览历史。
    var recordHistory: Bool = true
}

/// 二级页面栈条目（对应原版 NexioPixivApp.kt 的 sealed interface Page）。
enum Page: Hashable {
    case detail(DetailRoute)
    case viewer(ViewerSpec)
    case aiSettings
    case mutes
    case history
    case series(SeriesRef)
    case seriesShelf
    case pixivision(PixivisionItem)
    case collections
    case collection(CollectionItem)
    case following
    case account
    case tokenExport
    case tokenLogin
    case downloads
    case notify
    case settings
    case onboarding
    case user(Int64)
    case novel(Novel)
    case novelReader(Novel)
    case login
    case about
    case search
    case webBrowser(URL)
    case featureLog
    case comments(CommentRoute)
    case fanboxHome
    case fanboxSearch(String)
    case fanboxCreator(String)
    case fanboxTag(String)
    case fanboxPost(String, String)
    case fanboxFollowing
}

/// 应用路由：NavigationStack 的 path + push / pop；退出搜索页时清空 SearchSession。
/// 单例 `shared` 供后台/通知点击回调在 SwiftUI 之外跳转。
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    @Published var path: [Page] = [] {
        didSet {
            // 无论是自定义返回按钮、popToRoot 还是系统边缘滑动返回：只要离开搜索页就清空搜索态。
            if oldValue.contains(.search) && !path.contains(.search) {
                SearchSession.shared.clearOnLeave()
            }
            if path.count > oldValue.count, let page = path.last {
                FeatureLogRecorder.shared.record("页面进入", detail: Self.pageLabel(page))
            } else if path.count < oldValue.count {
                FeatureLogRecorder.shared.record("页面返回", detail: "depth=\(path.count)")
            }
        }
    }

    /// 功能日志只写路由类型，不记录搜索词、标签名、完整链接路径或作品正文。
    private static func pageLabel(_ page: Page) -> String {
        switch page {
        case .detail: return "detail"
        case .viewer: return "viewer"
        case .aiSettings: return "aiSettings"
        case .mutes: return "mutes"
        case .history: return "history"
        case .series: return "series"
        case .seriesShelf: return "seriesShelf"
        case .pixivision: return "pixivision"
        case .collections: return "collections"
        case .collection: return "collection"
        case .following: return "following"
        case .account: return "account"
        case .tokenExport: return "tokenExport"
        case .tokenLogin: return "tokenLogin"
        case .downloads: return "downloads"
        case .notify: return "notify"
        case .settings: return "settings"
        case .onboarding: return "onboarding"
        case .user: return "user"
        case .novel: return "novel"
        case .novelReader: return "reader"
        case .login: return "login"
        case .about: return "about"
        case .search: return "search"
        case .webBrowser(let url): return "web:\(url.host ?? "")"
        case .featureLog: return "featureLog"
        case .comments: return "comments"
        case .fanboxHome: return "fanboxHome"
        case .fanboxSearch: return "fanboxSearch"
        case .fanboxCreator: return "fanboxCreator"
        case .fanboxTag: return "fanboxTag"
        case .fanboxPost: return "fanboxPost"
        case .fanboxFollowing: return "fanboxFollowing"
        }
    }

    func push(_ page: Page) {
        path.append(page)
    }

    /// 应用内链接统一入口：选中的 pixiv / FANBOX / BOOTH 网页留在应用内浏览器，
    /// 登录/支付/订阅方案与其它站点交给系统浏览器。
    func openLink(_ url: URL, forceExternal: Bool = false) {
        FeatureLogRecorder.shared.record("打开链接", detail: url.host ?? "")
        if !forceExternal, let link = FanboxLink.parse(url.absoluteString) {
            switch link {
            case .creator(let creatorId):
                path.append(.fanboxCreator(creatorId))
            case .post(_, let postId):
                path.append(.fanboxPost(postId, ""))
            case .tag(let tag):
                path.append(.fanboxTag(tag))
            case .search(let query):
                path.append(.fanboxSearch(query))
            }
            return
        }
        if !forceExternal, WebBrowserPolicy.shouldOpenInApp(url) {
            path.append(.webBrowser(url))
        } else {
            WebBrowserPolicy.openExternal(url)
        }
    }

    /// 从列表卡片进入详情：按来源上下文生成 zoom sourceID（iOS 18+ 原生 zoom 用）。
    func pushDetail(_ illust: Illust, sourceContext: String? = nil, recordHistory: Bool = true) {
        let sourceID = sourceContext.map { ZoomContext.sourceID(context: $0, illustId: illust.id) }
        path.append(.detail(DetailRoute(illust: illust, zoomSourceID: sourceID, recordHistory: recordHistory)))
    }

    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func popToRoot() {
        path.removeAll()
    }
}
