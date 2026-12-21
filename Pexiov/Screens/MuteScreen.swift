import SwiftUI
import PexiovCore

/// 屏蔽管理（对应 Android 原版 `MuteScreen.kt`）：查看并解除本机屏蔽的作品 / 画师 / 标签 / 小说。
@MainActor
struct MuteScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var mutes = MuteStore.shared
    @State private var scrollOffset: CGFloat = 0

    private var grouped: [(MuteKind, String, [MuteEntry])] {
        let kinds: [(MuteKind, String)] = [
            (.work, I18n.t("屏蔽的作品")),
            (.user, I18n.t("屏蔽的画师")),
            (.tag, I18n.t("屏蔽的标签")),
            (.novel, I18n.t("屏蔽的小说")),
        ]
        return kinds.compactMap { kind, title in
            let items = mutes.entries.filter { $0.kind == kind }
            return items.isEmpty ? nil : (kind, title, items)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    if grouped.isEmpty {
                        StateCard(text: I18n.t("还没有屏蔽任何作品、画师或标签"))
                            .padding(.top, 24)
                    } else {
                        ForEach(Array(grouped.enumerated()), id: \.offset) { _, group in
                            VStack(alignment: .leading, spacing: 8) {
                                SmallTitle(text: group.1)
                                NexioCard(cornerRadius: 20, padding: 0) {
                                    VStack(spacing: 0) {
                                        ForEach(Array(group.2.enumerated()), id: \.offset) { _, entry in
                                            HStack(spacing: 12) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(entry.label)
                                                        .font(.system(size: 14, weight: .medium))
                                                        .foregroundStyle(colors.onSurface)
                                                        .lineLimit(1)
                                                    Text(entry.value)
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(colors.onSurfaceVariant)
                                                        .lineLimit(1)
                                                }
                                                Spacer(minLength: 0)
                                                FlatTextButton(text: I18n.t("解除")) {
                                                    Haptics.shared.impact(.light)
                                                    withAnimation(.easeOut(duration: 0.18)) {
                                                        mutes.setMuted(entry, false)
                                                    }
                                                }
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: I18n.t("屏蔽管理"),
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }
}
