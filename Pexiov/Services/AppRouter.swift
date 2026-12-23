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
        }
    }

    func push(_ page: Page) {
        path.append(page)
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
