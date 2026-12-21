import SwiftUI
import PexiovCore

/// 画师关注按钮（对应原版 `FollowButton.kt`）：
/// 未登录显示「登录后关注」，点击只提示；已登录先查一次关注态，点击在「关注 / 已关注」之间切换。
@MainActor
struct FollowButton: View {
    let userId: Int64

    @ObservedObject private var auth = AuthManager.shared
    @State private var following: Bool?
    @State private var busy = false
    @State private var hint: String?
    @State private var hintTask: Task<Void, Never>?

    private let repository = PixivRepository.shared

    private var label: String {
        if !auth.isLoggedIn { return I18n.t("登录后关注") }
        if busy { return I18n.t("处理中…") }
        return following == true ? I18n.t("已关注") : I18n.t("关注")
    }

    var body: some View {
        FlatTextButton(text: hint ?? label, enabled: !busy) {
            if userId <= 0 { return }
            if !auth.isLoggedIn {
                showHint(I18n.t("先在设置里登录"))
                return
            }
            if busy { return }
            busy = true
            let target = following != true
            Task {
                let result = await repository.setFollowing(userId: userId, follow: target)
                if case .success = result {
                    following = target
                } else {
                    showHint(I18n.t("操作失败"))
                }
                busy = false
            }
        }
        .task(id: "\(userId)-\(auth.isLoggedIn)") {
            if auth.isLoggedIn {
                following = await repository.isFollowing(userId: userId)
            } else {
                following = nil
            }
        }
    }

    private func showHint(_ text: String) {
        hint = text
        hintTask?.cancel()
        hintTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            hint = nil
        }
    }
}

/// 详情页的一行作者信息：头像 + 名字 +「UID / 附加信息」，右侧关注。点整行进画师主页。
@MainActor
struct AuthorRow: View {
    let userName: String
    let userId: Int64
    var meta: String = ""
    var onOpenUser: (Int64) -> Void = { _ in }

    @Environment(\.pexiovColors) private var colors
    @State private var avatarUrl = ""
    private let repository = PixivRepository.shared

    private var metaText: String {
        let uid = userId > 0 ? "UID \(userId)" : I18n.t("UID 未知")
        return uid + (meta.isEmpty ? "" : " · \(meta)")
    }

    var body: some View {
        HStack(spacing: 10) {
            RemoteImage(url: avatarUrl, contentMode: .fill) {
                colors.surfaceVariant
            }
            .frame(width: 36, height: 36)
            .clipShape(Circle())
            .background(Circle().fill(colors.surfaceVariant))

            VStack(alignment: .leading, spacing: 1) {
                Text(userName)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                Text(metaText)
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            FollowButton(userId: userId)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if userId > 0 {
                Haptics.shared.impact(.light)
                onOpenUser(userId)
            }
        }
        .task(id: userId) {
            if userId > 0 {
                avatarUrl = await repository.userAvatar(userId: userId)
            } else {
                avatarUrl = ""
            }
        }
    }
}
