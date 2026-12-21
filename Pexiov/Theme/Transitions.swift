import SwiftUI
import PexiovCore

// MARK: - 原生转场用的共享命名空间与来源上下文

private struct PexiovTransitionNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

private struct PexiovZoomContextKey: EnvironmentKey {
    static let defaultValue: String = ""
}

extension EnvironmentValues {
    /// 卡片 → 详情、详情主图 → 看图的共享转场命名空间（iOS 18+ 原生 zoom 用）。
    var pexiovTransitionNamespace: Namespace.ID? {
        get { self[PexiovTransitionNamespaceKey.self] }
        set { self[PexiovTransitionNamespaceKey.self] = newValue }
    }

    /// 当前页面的 zoom 来源上下文前缀：保证同一作品出现在多个列表时 sourceID 不冲突。
    var pexiovZoomContext: String {
        get { self[PexiovZoomContextKey.self] }
        set { self[PexiovZoomContextKey.self] = newValue }
    }
}

/// zoom 来源上下文常量（组件按环境里的前缀生成 sourceID，push 详情时用同一前缀拼目标 sourceID）。
enum ZoomContext {
    static let recommend = "recommend"
    static let ranking = "ranking"
    static let feed = "feed"
    static let favorites = "favorites"
    static let search = "search"

    static func user(_ userId: Int64) -> String { "user-\(userId)" }
    static func related(_ illustId: Int64) -> String { "related-\(illustId)" }
    static func authorWorks(_ illustId: Int64) -> String { "authorWorks-\(illustId)" }

    static func sourceID(context: String, illustId: Int64) -> String {
        "\(context)-\(illustId)"
    }

    static func viewerSourceID(illustId: Int64) -> String {
        "viewer-\(illustId)"
    }
}

// MARK: - iOS 18+ 原生 zoom 转场封装（低版本静默退回系统默认 push）

extension View {
    /// 标记卡片为 zoom 转场来源。
    @ViewBuilder
    func zoomTransitionSource(id: String?, namespace: Namespace.ID?) -> some View {
        if #available(iOS 18.0, *), let id, let namespace {
            self.matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }

    /// 给二级页挂上 zoom push/pop 转场（Reduce Motion 开启时退回系统默认转场，不做缩放）。
    func zoomNavigationTransition(sourceID: String?, namespace: Namespace.ID?) -> some View {
        modifier(ZoomNavigationTransitionModifier(sourceID: sourceID, namespace: namespace))
    }
}

@MainActor
private struct ZoomNavigationTransitionModifier: ViewModifier {
    let sourceID: String?
    let namespace: Namespace.ID?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), !reduceMotion, let sourceID, let namespace {
            content.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            content
        }
    }
}

// MARK: - 横向分页进度追踪（底栏滑块跟手）

struct PagerProgressPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// iOS 17 兜底：用命名坐标空间的 minX 换算分页进度；iOS 18+ 由 onScrollGeometryChange 接管，这里退化成空视图。
@MainActor
struct PagerOffsetReporter: View {
    let pageWidth: CGFloat

    var body: some View {
        if #available(iOS 18.0, *) {
            Color.clear
        } else {
            GeometryReader { geo in
                Color.clear.preference(
                    key: PagerProgressPreferenceKey.self,
                    value: pageWidth > 0 ? -geo.frame(in: .named("tabPagerSpace")).minX / pageWidth : 0
                )
            }
        }
    }
}

extension View {
    /// 输出水平分页的连续进度（0...maxProgress）：iOS 18+ 用 onScrollGeometryChange，iOS 17 退回 PreferenceKey。
    @ViewBuilder
    func trackPagerProgress(pageWidth: CGFloat, maxProgress: CGFloat, onChange: @escaping (CGFloat) -> Void) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollGeometryChange(for: CGFloat.self) { geometry in
                guard geometry.containerSize.width > 0 else { return 0 }
                return min(max(geometry.contentOffset.x / geometry.containerSize.width, 0), maxProgress)
            } action: { _, newValue in
                onChange(newValue)
            }
        } else {
            self.coordinateSpace(name: "tabPagerSpace")
                .onPreferenceChange(PagerProgressPreferenceKey.self) { value in
                    onChange(min(max(value, 0), maxProgress))
                }
        }
    }
}
