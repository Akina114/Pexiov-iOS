import SwiftUI
import Observation
import PexiovCore

/// 滚动偏移观测：屏幕的 ScrollView 命名 `.coordinateSpace(name: "pexiovScroll")`，
/// 内容顶部放 `ScrollOffsetReporter()`，外层 `.onPreferenceChange` 更新偏移量。
struct ScrollOffsetPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

@MainActor
struct ScrollOffsetReporter: View {
    var body: some View {
        GeometryReader { geo in
            Color.clear.preference(
                key: ScrollOffsetPreferenceKey.self,
                value: geo.frame(in: .named("pexiovScroll")).minY
            )
        }
        .frame(height: 0)
    }
}

/// 统一的滚动偏移追踪（iOS 18+ 用 onScrollGeometryChange 持续回调；iOS 17 退回命名坐标空间 PreferenceKey）。
extension View {
    @ViewBuilder
    func trackScrollOffset(_ onChange: @escaping (CGFloat) -> Void) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, newValue in
                onChange(newValue)
            }
        } else {
            self.coordinateSpace(name: "pexiovScroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                    onChange(max(0, -value))
                }
        }
    }
}

/// 渐进模糊顶栏背景：材质模糊 + 自上而下渐隐遮罩 + 表面色渐染。
@MainActor
struct ProgressiveBlurTopBar: View {
    var height: CGFloat
    var blurAlpha: Double = 1
    var tintIntensity: Double = 0.12
    var edgeFadeStart: Double = 0.62

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        ZStack(alignment: .top) {
            if blurAlpha > 0.001 {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: edgeFadeStart),
                                .init(color: .black.opacity(0.5), location: (edgeFadeStart + 1) / 2),
                                .init(color: .clear, location: 1),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .opacity(blurAlpha)
            }
            LinearGradient(
                stops: [
                    .init(color: colors.pageBackground.opacity(min(1, tintIntensity * 1.0 * blurAlpha)), location: 0),
                    .init(color: colors.pageBackground.opacity(min(1, tintIntensity * 0.55 * blurAlpha)), location: 0.7),
                    .init(color: colors.pageBackground.opacity(0), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(height: height, alignment: .top)
        .allowsHitTesting(false)
    }
}

/// 主页各 tab 的折叠进度存储（0...1）。独立 `@Observable` 模型：
/// 滚动时只刷新真正读取进度的顶栏，MainContainer 与各 tab 列表页不再每帧重算。
@MainActor
@Observable
final class TabScrollStore {
    private var progressByTab: [Int: CGFloat] = [:]

    /// 归一化到 0...1 并钳制（56pt 折叠距离与 MainTopBar 一致）；值没变就跳过写入，避免无效刷新。
    func update(offset: CGFloat, for tab: Int, collapseDistance: CGFloat = 56) {
        let progress = min(max(offset / max(collapseDistance, 1), 0), 1)
        guard progressByTab[tab] != progress else { return }
        progressByTab[tab] = progress
    }

    func scrollOffset(for tab: Int, collapseDistance: CGFloat = 56) -> CGFloat {
        (progressByTab[tab] ?? 0) * collapseDistance
    }
}

/// 隔离滚动进度读取：只有这个视图在滚动时重算，MainContainer 不读取进度。
@MainActor
struct MainTopBarHost: View {
    let store: TabScrollStore
    let tab: Int
    let title: String
    let showSearch: Bool
    let onSearch: () -> Void

    var body: some View {
        MainTopBar(
            title: title,
            showSearch: showSearch,
            onSearch: onSearch,
            scrollOffset: store.scrollOffset(for: tab)
        )
    }
}

/// 主页顶栏（手机竖屏）：渐进模糊 + 折叠大标题 + 搜索圆钮。
@MainActor
struct MainTopBar: View {
    let title: String
    var showSearch: Bool
    var onSearch: () -> Void
    var scrollOffset: CGFloat

    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        let progress = min(max(scrollOffset / 56, 0), 1)
        let totalHeight = PexiovLayout.mainTopBarHeight
        ZStack(alignment: .top) {
            // 主页内容从屏幕顶边铺起（edge-to-edge），模糊层要盖住状态栏 + 折叠标题区。
            ProgressiveBlurTopBar(height: metrics.safeTop + totalHeight, blurAlpha: Double(progress), tintIntensity: 0.2)
            VStack(spacing: 0) {
                ZStack {
                    Text(title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                        .opacity(progress)
                    HStack {
                        Spacer()
                        if showSearch {
                            GlassIconButton(systemName: "magnifyingglass", label: I18n.t("搜索"), size: 40, iconSize: 19, action: onSearch)
                        }
                    }
                }
                .frame(height: 56)
                .padding(.horizontal, 16)

                HStack {
                    Text(title)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(colors.onSurface)
                        .opacity(1 - progress)
                        .offset(y: -10 * progress)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .frame(height: totalHeight - 56)
            }
            .padding(.top, metrics.safeTop)
        }
        .frame(height: metrics.safeTop + totalHeight, alignment: .top)
    }
}

/// 平板宽屏顶栏：标题居中贴右内容区，搜索按钮在右上角。
@MainActor
struct WideTopBar: View {
    let title: String
    let showSearch: Bool
    let onSearch: () -> Void

    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        HStack {
            Spacer()
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(colors.onSurface)
            Spacer()
        }
        .overlay(alignment: .trailing) {
            if showSearch {
                GlassIconButton(systemName: "magnifyingglass", label: I18n.t("搜索"), size: 40, iconSize: 19, action: onSearch)
                    .padding(.trailing, 24)
            }
        }
        .frame(height: 64)
        .padding(.leading, metrics.leadingInset)
    }
}

/// 二级页顶栏：返回圆钮 + 居中标题 + 尾部动作；可选折叠大标题与渐进模糊。
@MainActor
struct DetailTopBar: View {
    let title: String
    var showLargeTitle: Bool = false
    var scrollOffset: CGFloat = 0
    var onBack: (() -> Void)? = nil
    var trailing: AnyView? = nil

    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        let progress = showLargeTitle ? min(max(scrollOffset / 44, 0), 1) : 1
        let extra = showLargeTitle ? PexiovLayout.detailLargeTitleHeight : 0
        let total = PexiovLayout.collapsedTopBarHeight + extra
        ZStack(alignment: .top) {
            ProgressiveBlurTopBar(height: metrics.safeTop + total + 12, blurAlpha: Double(progress), tintIntensity: 0.12)
                .offset(y: -metrics.safeTop)
            VStack(spacing: 0) {
                ZStack {
                    Text(title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                        .padding(.horizontal, 64)
                        .opacity(progress)
                    HStack {
                        if let onBack {
                            GlassIconButton(systemName: "chevron.left", label: I18n.t("返回"), size: 40, iconSize: 20, iconOffset: CGSize(width: -1.5, height: 0)) {
                                onBack()
                            }
                        } else {
                            Color.clear.frame(width: 40, height: 40)
                        }
                        Spacer()
                        if let trailing {
                            trailing
                        } else {
                            Color.clear.frame(width: 40, height: 40)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                .frame(height: PexiovLayout.collapsedTopBarHeight)

                if showLargeTitle {
                    HStack {
                        Text(title)
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(2)
                            .opacity(1 - progress)
                            .offset(y: -10 * progress)
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .frame(height: PexiovLayout.detailLargeTitleHeight, alignment: .bottomLeading)
                    .padding(.bottom, 4)
                }
            }
        }
        .frame(height: total, alignment: .top)
    }
}

/// 二级页内容顶部留白：状态栏之外，给折叠顶栏 / 固定顶栏让位。
enum DetailLayout {
    static func contentTopPadding(showLargeTitle: Bool, hasOverlayBar: Bool) -> CGFloat {
        if !hasOverlayBar { return 12 }
        if showLargeTitle {
            return PexiovLayout.collapsedTopBarHeight + PexiovLayout.detailLargeTitleHeight + 8
        }
        return PexiovLayout.collapsedTopBarHeight + 12
    }
}
