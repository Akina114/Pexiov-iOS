import SwiftUI
import PexiovCore

/// 登录页（Android 原版是内嵌 WebView；iOS 走系统 ASWebAuthenticationSession 做 PKCE 授权）。
/// 本页作为宿主：进入后自动拉起系统授权页，展示状态 / 失败原因并允许重试。
@MainActor
struct LoginScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var auth = AuthManager.shared

    @State private var status: String?
    @State private var failed: String?
    @State private var working = false
    @State private var started = false

    var body: some View {
        ZStack {
            colors.background.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button {
                        router.pop()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭")

                    Text(status ?? "登录 pixiv")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                Spacer()

                VStack(spacing: 16) {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .font(.system(size: 56, weight: .light))
                        .foregroundStyle(colors.primary)
                    Text("使用 pixiv 官方登录页授权")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                    Text("登录走 OAuth PKCE，不经过任何第三方服务器；令牌只保存在本机钥匙串。")
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                    if working {
                        ProgressView()
                    }
                    if let failed {
                        Text(failed)
                            .font(.system(size: 13))
                            .foregroundStyle(colors.error)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }
                    FlatTextButton(
                        text: working ? "请稍候…" : (failed == nil ? "打开 pixiv 登录页" : "重新登录"),
                        primary: true,
                        enabled: !working
                    ) {
                        startLogin()
                    }
                    .padding(.top, 4)
                    if failed != nil {
                        FlatTextButton(text: "改用 Refresh Token 登录") {
                            router.push(.tokenLogin)
                        }
                    }
                }
                .padding(.horizontal, 24)

                Spacer()
                Spacer()
            }
        }
        .onAppear {
            if !started {
                started = true
                startLogin()
            }
        }
    }

    private func startLogin() {
        if working { return }
        working = true
        failed = nil
        status = "正在打开 pixiv 登录页…"
        Task {
            let result = await AuthManager.shared.login()
            working = false
            switch result {
            case .success:
                status = "登录成功"
                Haptics.shared.success()
                router.pop()
            case .failure(let error):
                let message = (error as? PixivError)?.message ?? error.localizedDescription
                status = "登录失败，请重试"
                failed = message
            }
        }
    }
}
