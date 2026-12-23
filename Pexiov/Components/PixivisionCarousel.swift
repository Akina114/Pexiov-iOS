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
            let height = width * 9 / 16
            VStack(spacing: 9) {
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
                                        .init(color: .black.opacity(0.20), location: 0),
                                        .init(color: .clear, location: 0.30),
                                        .init(color: .black.opacity(0.72), location: 1),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )

                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 7) {
                                        HStack(spacing: 5) {
                                            Image(systemName: "sparkles")
                                                .font(.system(size: 10, weight: .semibold))
                                            Text("pixivision")
                                                .font(.system(size: 11, weight: .semibold))
                                        }
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(Color.black.opacity(0.36)))
                                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.6))

                                        if !item.category.isEmpty {
                                            Text(item.category)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(
                                                    Capsule().fill(
                                                        MangaTags.isManga(item.category)
                                                            ? colors.primary.opacity(0.92)
                                                            : Color.black.opacity(0.36)
                                                    )
                                                )
                                                .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.6))
                                        }
                                        Spacer(minLength: 0)
                                    }

                                    Spacer(minLength: 0)

                                    Text(item.title)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                        .shadow(color: Color.black.opacity(0.30), radius: 4, x: 0, y: 1)
                                }
                                .padding(14)
                            }
                            .frame(width: width, height: height)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                            )
                            .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 7)
                            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(width: width, height: height)

                if items.count > 1 {
                    HStack(spacing: 5) {
                        ForEach(Array(items.indices), id: \.self) { index in
                            let active = index == page
                            Capsule(style: .continuous)
                                .fill(active ? colors.primary : colors.onSurfaceVariant.opacity(0.28))
                                .frame(width: active ? 16 : 6, height: 6)
                        }
                    }
                    .frame(height: 8)
                    .animation(.easeInOut(duration: 0.22), value: page)
                }
            }
            .onChange(of: items.count) { _, count in
                if page >= count { page = 0 }
            }
        }
    }
}
