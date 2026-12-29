import SwiftUI
import PexiovCore

/// 平板侧栏导航状态（persist 到 PrefsKeys，对齐原版 TabletNavSideState）。
@MainActor
final class TabletNavState: ObservableObject {
    static let shared = TabletNavState()

    @Published var expanded: Bool {
        didSet { UserDefaults.standard.set(expanded, forKey: PrefsKeys.tabletSidebarExpanded) }
    }
    @Published var topBarMode: Bool {
        didSet { UserDefaults.standard.set(topBarMode, forKey: PrefsKeys.tabletTopBarMode) }
    }

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: PrefsKeys.tabletSidebarExpanded) != nil {
            expanded = defaults.bool(forKey: PrefsKeys.tabletSidebarExpanded)
        } else {
            expanded = true
        }
        topBarMode = defaults.bool(forKey: PrefsKeys.tabletTopBarMode)
    }
}

/// 侧栏几何口径（对齐原版 PexiovNavigationRail.kt）。
enum TabletNavMetrics {
    static let sideWidthFraction: CGFloat = 0.22
    static let expandedMinWidth: CGFloat = 200
    static let railWidth: CGFloat = 84
    static let sideInset: CGFloat = 12

    static func expandedWidth(screenWidth: CGFloat) -> CGFloat {
        max(screenWidth * sideWidthFraction, expandedMinWidth + sideInset)
    }

    static func isExpanded(sideExpanded: Bool, isPortrait: Bool) -> Bool {
        sideExpanded && !isPortrait
    }

    static func totalWidth(screenWidth: CGFloat, sideExpanded: Bool, isPortrait: Bool) -> CGFloat {
        let expanded = isExpanded(sideExpanded: sideExpanded, isPortrait: isPortrait)
        return expanded ? expandedWidth(screenWidth: screenWidth) : sideInset + railWidth
    }
}

/// 宽屏左侧玻璃导航栏（PexiovNavigationRail）：展开态带图标 + 文字，收起态为图标轨。
@MainActor
struct PexiovNavigationRail: View {
    let selectedTab: Int
    let onSelect: (Int) -> Void

    @ObservedObject private var state = TabletNavState.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors

    private var items: [(icon: String, label: String)] {
        [
            ("megaphone.fill", L10n.commonForYou),
            ("arrow.up.arrow.down", L10n.commonRanking),
            ("person.2.fill", L10n.commonFeed),
            ("heart.fill", L10n.commonSaved),
            ("person.crop.circle.fill", L10n.commonProfile),
        ]
    }

    var body: some View {
        let expanded = TabletNavMetrics.isExpanded(sideExpanded: state.expanded, isPortrait: metrics.isPortrait)
        let totalWidth = TabletNavMetrics.totalWidth(
            screenWidth: metrics.width,
            sideExpanded: state.expanded,
            isPortrait: metrics.isPortrait
        )
        let panelWidth = totalWidth - TabletNavMetrics.sideInset

        VStack(alignment: expanded ? .leading : .center, spacing: 4) {
            HStack(spacing: 4) {
                Button {
                    Haptics.shared.impact(.light)
                    state.expanded.toggle()
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Button {
                    Haptics.shared.impact(.light)
                    state.topBarMode.toggle()
                } label: {
                    Image(systemName: "macwindow")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, expanded ? 12 : 4)
            .padding(.top, 12)
            .padding(.bottom, 8)

            VStack(spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    let selected = index == selectedTab
                    Button {
                        Haptics.shared.select()
                        onSelect(index)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: item.icon)
                                .font(.system(size: 19, weight: .semibold))
                                .frame(width: 24)
                            if expanded {
                                Text(item.label)
                                    .font(.system(size: 16, weight: selected ? .semibold : .medium))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                        }
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, expanded ? 14 : 0)
                        .frame(maxWidth: expanded ? .infinity : 52, minHeight: 48, alignment: expanded ? .leading : .center)
                        .background {
                            if selected {
                                Capsule(style: .continuous)
                                    .fill(colors.onSurface.opacity(0.085))
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, expanded ? 12 : 0)

            Spacer(minLength: 0)
        }
        .frame(width: panelWidth, alignment: expanded ? .leading : .center)
        .frame(maxHeight: .infinity, alignment: .top)
        .pexiovGlass(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(.leading, TabletNavMetrics.sideInset)
        .frame(width: totalWidth, alignment: .leading)
    }
}
