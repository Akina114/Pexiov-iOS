import SwiftUI
import PexiovCore

/// 底栏（对应原版 `PexiovBottomBar.kt` + `PexiovLiquidBottomBar.kt`）：
/// 居中悬浮的玻璃胶囊，每格占屏宽 0.21（4 格合计 0.84）；iOS 26+ 使用原生 Liquid Glass（`.glassEffect`），
/// 拖动带按压反馈 + Metal 果冻拉伸回弹；旧系统退回 ultraThinMaterial 胶囊。
@MainActor
struct PexiovBottomBar: View {
    let selectedIndex: Int
    /// 水平分页的实时进度（用户滑动页面时传入，底栏滑块 1:1 跟手）；拖底栏/程序切页期间为 nil。
    var livePagerProgress: CGFloat? = nil
    let onSelect: (Int) -> Void

    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var items: [(icon: String, label: String)] {
        [
            ("megaphone.fill", L10n.commonForYou),
            ("arrow.up.arrow.down", L10n.commonRanking),
            ("person.2.fill", L10n.commonFeed),
            ("heart.fill", L10n.commonSaved),
            ("person.crop.circle.fill", L10n.commonProfile),
        ]
    }

    @State private var dragValue: CGFloat = 0
    @State private var pressProgress: CGFloat = 0
    @State private var panelOffset: CGFloat = 0
    @State private var isDragging = false
    @State private var settlingFromDock = false

    var body: some View {
        let count = items.count
        let barWidth = metrics.width * PexiovLayout.bottomBarPillWidthFraction
        let tabWidth = (barWidth - 8) / CGFloat(max(count, 1))
        // 滑块位置：拖底栏时跟手；用户左右滑页时跟分页实时进度；底栏松手回弹期间用本地 spring。
        let sliderValue: CGFloat = {
            if isDragging { return dragValue }
            if !settlingFromDock, let livePagerProgress {
                return min(max(livePagerProgress, 0), CGFloat(count - 1))
            }
            return dragValue
        }()
        let nearest = Int(min(max(sliderValue.rounded(), 0), CGFloat(count - 1)))
        let activePress: CGFloat = reduceMotion ? 0 : pressProgress

        ZStack(alignment: .leading) {
            // 原生 iOS 液态玻璃胶囊底
            DockBarGlass(width: barWidth)

            // 选中滑块（iOS 26+ 原生交互式液态玻璃胶囊）
            DockSliderGlass(tabWidth: tabWidth, pressProgress: activePress)
                .offset(x: 4 + sliderValue * tabWidth)

            // 图标行
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    let selected = index == nearest
                    VStack(spacing: 2) {
                        Image(systemName: item.icon)
                            .font(.system(size: 20, weight: .semibold))
                            .frame(height: 24)
                        Text(item.label)
                            .font(.system(size: 11, weight: selected ? .medium : .regular))
                    }
                    .foregroundStyle(colors.onSurfaceContainer.opacity(selected ? 0.95 : 0.8))
                    .frame(width: tabWidth, height: PexiovLayout.bottomBarHeight)
                    .scaleEffect(1 + 0.2 * activePress)
                    .contentShape(Rectangle())
                }
            }
            .padding(.horizontal, 4)
            .frame(width: barWidth, height: PexiovLayout.bottomBarHeight)
            .distortionEffect(
                ShaderLibrary.jellyStretch(
                    .float(Float(barWidth)),
                    .float(Float(PexiovLayout.bottomBarHeight)),
                    .float(Float(panelOffset)),
                    .float(Float(activePress))
                ),
                maxSampleOffset: CGSize(width: 40, height: 40)
            )
        }
        .frame(width: barWidth, height: PexiovLayout.bottomBarHeight)
        .scaleEffect(1 + (16 / max(barWidth, 1)) * activePress)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !isDragging {
                        isDragging = true
                        settlingFromDock = false
                        Haptics.shared.impact(.light)
                        if !reduceMotion {
                            withAnimation(.smooth(duration: 0.15)) { pressProgress = 1 }
                        }
                    }
                    let dx = value.translation.width
                    let raw = CGFloat(selectedIndex) + dx / tabWidth
                    dragValue = min(max(raw, 0), CGFloat(count - 1))
                    // 胶囊跟手横移的果冻位移：4dp × 方向 × EaseOut(|fraction|)；Reduce Motion 下不做形变。
                    if reduceMotion {
                        panelOffset = 0
                    } else {
                        let fraction = min(max(dx / barWidth, -1), 1)
                        let sign: CGFloat = fraction > 0 ? 1 : (fraction < 0 ? -1 : 0)
                        panelOffset = 4 * sign * (1 - pow(1 - abs(fraction), 2))
                    }
                }
                .onEnded { value in
                    let dx = value.translation.width
                    let target: Int
                    if abs(dx) < 4 {
                        // 点击：按落点取格
                        let localX = value.location.x - 4
                        target = min(max(Int(floor(localX / tabWidth)), 0), count - 1)
                    } else {
                        // 松手：按跟手位置（含少量预测）落回最近的格
                        let predicted = dragValue + (value.predictedEndTranslation.width - dx) / tabWidth * 0.35
                        target = min(max(Int(predicted.rounded()), 0), count - 1)
                    }
                    settlingFromDock = true
                    let settleAnimation: Animation = reduceMotion ? .easeOut(duration: 0.2) : .snappy(duration: 0.34, extraBounce: 0.04)
                    withAnimation(settleAnimation) {
                        dragValue = CGFloat(target)
                        pressProgress = 0
                        panelOffset = 0
                        isDragging = false
                    }
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 420_000_000)
                        settlingFromDock = false
                    }
                    if target != selectedIndex {
                        Haptics.shared.select()
                        onSelect(target)
                    }
                }
        )
        .onAppear {
            dragValue = CGFloat(selectedIndex)
        }
        .onChange(of: selectedIndex) { _, newValue in
            if !isDragging, !settlingFromDock {
                let animation: Animation = reduceMotion ? .easeOut(duration: 0.2) : .snappy(duration: 0.34, extraBounce: 0.04)
                withAnimation(animation) {
                    dragValue = CGFloat(newValue)
                }
            }
        }
    }

}

/// Dock 胶囊底：iOS 26+ 走原生 Liquid Glass；旧系统退回 ultraThinMaterial + 高光描边的柔光胶囊。
@MainActor
private struct DockBarGlass: View {
    let width: CGFloat

    var body: some View {
        if #available(iOS 26.0, *) {
            Color.clear
                .frame(width: width, height: PexiovLayout.bottomBarHeight)
                .glassEffect(.regular, in: Capsule(style: .continuous))
        } else {
            Color.clear
                .frame(width: width, height: PexiovLayout.bottomBarHeight)
                .pexiovGlass(Capsule(style: .continuous))
        }
    }
}

/// Dock 选中滑块：iOS 26+ 原生交互式液态玻璃；旧系统用白色半透明胶囊。
@MainActor
private struct DockSliderGlass: View {
    let tabWidth: CGFloat
    let pressProgress: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if #available(iOS 26.0, *) {
            Color.clear
                .frame(width: tabWidth, height: PexiovLayout.bottomBarHeight - 8)
                .glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
        } else {
            Capsule(style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.62))
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(colorScheme == .dark ? Color.gray : Color.white, lineWidth: 1.2 * pressProgress)
                        .opacity(0.5 * pressProgress)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.55), lineWidth: 0.8)
                )
                .shadow(color: Color.black.opacity(0.10 * (0.45 + pressProgress)), radius: 8, x: 0, y: 3)
                .frame(width: tabWidth, height: PexiovLayout.bottomBarHeight - 8)
        }
    }
}
