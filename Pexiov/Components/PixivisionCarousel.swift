import SwiftUI
import PexiovCore

/// 推荐页顶部的 pixivision 特辑卡片（对应原版 `PixivisionCarousel`）：
/// 大图 + 站名 + 标题，下面一排圆点；左右滑动切换。
@MainActor
struct PixivisionCarousel: View {
    let items: [PixivisionItem]
    let width: CGFloat
    let onOpen: (PixivisionItem) -> Void

    @Environment(\.pexiovColors) private var colors
    @State private var page = 0

    var body: some View {
        if !items.isEmpty {
            let height = width * 10 / 16
            VStack(spacing: 8) {
                TabView(selection: $page) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        Button {
                            Haptics.shared.impact(.light)
                            onOpen(item)
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                RemoteImage(url: item.coverUrl, contentMode: .fill) {
                                    colors.surfaceVariant
                                }
                                .frame(width: width, height: height)
                                .clipped()

                                LinearGradient(
                                    stops: [
                                        .init(color: .clear, location: 0.35),
                                        .init(color: .black.opacity(0.72), location: 1),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("pixivision")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.85))
                                    Text(item.title)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                            }
                            .frame(width: width, height: height)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(width: width, height: height)

                if items.count > 1 {
                    HStack(spacing: 6) {
                        ForEach(Array(items.indices), id: \.self) { index in
                            let active = index == page
                            Circle()
                                .fill(active ? colors.onSurface : colors.onSurfaceVariant.opacity(0.35))
                                .frame(width: active ? 7 : 6, height: active ? 7 : 6)
                        }
                    }
                    .frame(height: 10)
                }
            }
            .onChange(of: items.count) { _, count in
                if page >= count { page = 0 }
            }
        }
    }
}
