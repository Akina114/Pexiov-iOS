import SwiftUI
import PexiovCore

/// 画师关注按钮（对应原版 `FollowButton.kt`）：
/// 一颗圆形加号按钮（已关注时换成对勾）；未登录点一下只提示，已登录先查一次关注态，点击在「关注 / 已关注」之间切换。
@MainActor
struct FollowButton: View {
    let userId: Int64
    var initialFollowing: Bool? = nil

    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var auth = AuthManager.shared
    @State private var following: Bool?
    @State private var busy = false
    @State private var hint: String?
    @State private var hintTask: Task<Void, Never>?

    private let repository = PixivRepository.shared

    private var label: String {
        if !auth.isLoggedIn { return L10n.followSignInToFollow }
        if following == true { return L10n.followFollowing2 }
        return L10n.followFollow
    }

    var body: some View {
        Button {
            tap()
        } label: {
            ZStack {
                Circle()
                    .fill(backgroundColor)
                if busy {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(following == true ? colors.primary : Color.white)
                        .scaleEffect(0.7)
                } else if following == true {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(colors.primary)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white)
                }
            }
            .frame(width: 36, height: 36)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .overlay(alignment: .top) {
            if let hint {
                Text(hint)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule(style: .continuous).fill(colors.surfaceContainerHigh))
                    .shadow(color: Color.black.opacity(0.12), radius: 6, x: 0, y: 2)
                    .fixedSize()
                    .offset(y: 42)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: hint)
        .task(id: "\(userId)-\(auth.isLoggedIn)") {
            if !auth.isLoggedIn {
                following = nil
            } else if let initialFollowing, following == nil {
                following = initialFollowing
            } else {
                following = await repository.isFollowing(userId: userId)
            }
        }
        .accessibilityLabel(label)
    }

    private var backgroundColor: Color {
        following == true ? colors.primary.opacity(0.10) : colors.primary
    }

    private func tap() {
        if userId <= 0 { return }
        if !auth.isLoggedIn {
            showHint(L10n.followSignInFromSettingsFirst)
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
                showHint(L10n.followActionFailed)
            }
            busy = false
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
        let uid = userId > 0 ? "UID \(userId)" : L10n.followUnknownUid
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
