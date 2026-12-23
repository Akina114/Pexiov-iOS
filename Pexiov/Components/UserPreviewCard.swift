import SwiftUI
import PexiovCore

/// 推荐用户 / 用户搜索卡：头像 + 名字 + UID + 关注按钮 + 最多 3 张作品预览。
@MainActor
struct UserPreviewCard: View {
    let user: PixivUser
    var onOpen: (Int64) -> Void = { _ in }

    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var settings = SettingsStore.shared

    private var previews: [UserPreviewThumb] {
        var seen = Set<String>()
        return user.previews
            .filter { !$0.url.isEmpty }
            .filter { $0.rating < 1 || (settings.r18Enabled && ($0.rating < 2 || settings.r18gEnabled)) }
            .filter { seen.insert($0.url).inserted }
            .prefix(3)
            .map { $0 }
    }

    private var subtitle: String {
        if !user.account.isEmpty { return "@\(user.account)" }
        return "UID \(user.userId)"
    }

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(colors.primaryContainer)
                        Text(String(user.name.prefix(1)))
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(colors.onPrimaryContainer)
                        if !user.avatarUrl.isEmpty {
                            RemoteImage(url: user.avatarUrl, contentMode: .fill) {
                                Color.clear
                            }
                            .frame(width: 44, height: 44)
                            .clipShape(Circle())
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.name)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    FollowButton(userId: user.userId, initialFollowing: user.isFollowed)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant.opacity(0.6))
                }

                if !previews.isEmpty {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3),
                        spacing: 6
                    ) {
                        ForEach(previews, id: \.url) { preview in
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                                .overlay {
                                    RemoteImage(url: preview.url, contentMode: .fill) {
                                        colors.surfaceVariant
                                    }
                                }
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        ForEach(0..<(3 - previews.count), id: \.self) { _ in
                            Color.clear.aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            .padding(12)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onTapGesture {
                guard user.userId > 0 else { return }
                Haptics.shared.impact(.light)
                onOpen(user.userId)
            }
        }
    }
}
