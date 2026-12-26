import SwiftUI
import PexiovCore

/// 推荐页顶部的 pixivision 特辑卡片（对应原版 `PixivisionCarousel`）：
/// 大图 + 站名 + 标题，下面一排圆点；自动左右轮播，首尾循环滑动。
@MainActor
struct PixivisionCarousel: View {
    let items: [PixivisionItem]
    let width: CGFloat
    let onOpen: (PixivisionItem) -> Void

    @Environment(\.pexiovColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    @State private var wrapTask: Task<Void, Never>?

    private var isLooping: Bool { items.count > 1 }

    /// 多图时首尾各放一张副本，让第一张向右滑 / 最后一张向左滑都有落点。
    private var displayItems: [PixivisionItem] {
        guard let first = items.first, let last = items.last, isLooping else { return items }
        return [last] + items + [first]
    }

    private var currentIndex: Int {
        guard isLooping, !items.isEmpty else { return 0 }
        if page == 0 { return items.count - 1 }
        if page == items.count + 1 { return 0 }
        return min(max(page - 1, 0), items.count - 1)
    }

    private var autoAdvanceID: String {
        "\(items.map(\.id).map { String($0) }.joined(separator: ","))|\(page)"
    }

    var body: some View {
        if !items.isEmpty {
            let height = width * 9 / 16
            VStack(spacing: 9) {
                TabView(selection: $page) {
                    ForEach(Array(displayItems.enumerated()), id: \.offset) { index, item in
                        card(item)
                            .frame(width: width, height: height)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                            )
                            .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 7)
                            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(width: width, height: height)

                if isLooping {
                    HStack(spacing: 5) {
                        ForEach(Array(items.indices), id: \.self) { index in
                            let active = index == currentIndex
                            Capsule(style: .continuous)
                                .fill(active ? colors.primary : colors.onSurfaceVariant.opacity(0.28))
                                .frame(width: active ? 16 : 6, height: 6)
                        }
                    }
                    .frame(height: 8)
                    .animation(.easeInOut(duration: 0.22), value: currentIndex)
                }
            }
            .onChange(of: items.map(\.id), initial: true) { _, _ in
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    page = isLooping ? 1 : 0
                }
            }
            .onChange(of: page) { _, newValue in
                guard isLooping else { return }
                wrapTask?.cancel()
                wrapTask = nil
                if newValue == 0 || newValue == items.count + 1 {
                    let target = newValue == 0 ? items.count : 1
                    // 等原生翻页动画落稳后再无动画归位到真实页；首尾副本画面一致，不会看到跳变。
                    wrapTask = Task { @MainActor in
                        do {
                            try await Task.sleep(nanoseconds: 500_000_000)
                        } catch {
                            return
                        }
                        guard !Task.isCancelled, page == newValue else { return }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            page = target
                        }
                    }
                }
            }
            .onDisappear {
                wrapTask?.cancel()
                wrapTask = nil
            }
            .task(id: autoAdvanceID) {
                guard isLooping, !reduceMotion else { return }
                do {
                    try await Task.sleep(nanoseconds: 4_000_000_000)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                let next = min(max(page, 1) + 1, items.count + 1)
                withAnimation(.easeInOut(duration: 0.45)) {
                    page = next
                }
            }
        }
    }

    @ViewBuilder
    private func card(_ item: PixivisionItem) -> some View {
        let height = width * 9 / 16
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
