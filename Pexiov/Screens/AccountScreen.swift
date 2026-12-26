import SwiftUI
import UIKit
import PexiovCore

/// 账号页（对应原版 `AccountScreen.kt`）：账号资料 + Refresh Token 导出 / 主动轮换。
@MainActor
struct AccountScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @Environment(\.openURL) private var openURL
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var web = PixivWebSession.shared
    @State private var busy = false
    @State private var status = ""
    @State private var scrollOffset: CGFloat = 0
    @State private var works: [Illust] = []
    @State private var worksLoading = true

    private var infoRows: [(String, String)] {
        let info = auth.accountInfo
        let email = info.maskedEmail.isEmpty ? I18n.t("未提供") : info.maskedEmail
        let verified: String
        switch info.verified {
        case true: verified = I18n.t("已验证")
        case false: verified = I18n.t("未验证")
        case nil: verified = I18n.t("未知")
        }
        let rating: String
        switch info.rating {
        case 0: rating = I18n.t("全年龄")
        case 1: rating = "R-18"
        case 2: rating = "R-18G"
        default: rating = I18n.t("未知")
        }
        let method: String
        switch info.method {
        case "web": method = I18n.t("网页授权")
        case "token": method = "Refresh Token"
        case "": method = I18n.t("未知")
        default: method = info.method
        }
        let premium: String
        if info.premium == true || auth.isPremium {
            premium = I18n.t("pixiv 会员")
        } else if info.premium == false {
            premium = I18n.t("普通用户")
        } else {
            premium = I18n.t("未知")
        }
        let expires: String
        if info.expiresAt > 0 {
            let date = Date(timeIntervalSince1970: Double(info.expiresAt) / 1000)
            expires = date.formatted(date: .abbreviated, time: .shortened)
        } else {
            expires = I18n.t("未知")
        }
        return [
            (I18n.t("昵称"), auth.userName.isEmpty ? "-" : auth.userName),
            (I18n.t("用户名"), info.handle.isEmpty ? "-" : "@\(info.handle)"),
            ("UID", String(auth.userId)),
            (I18n.t("邮箱"), email),
            (I18n.t("邮箱验证"), verified),
            (I18n.t("内容分级"), rating),
            (I18n.t("会员状态"), premium),
            (I18n.t("登录方式"), method),
            (I18n.t("凭证到期"), expires),
        ]
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    ScrollOffsetReporter()
                    SettingsGroup(title: I18n.t("账号资料")) {
                        ForEach(Array(infoRows.enumerated()), id: \.offset) { index, row in
                            BasicRow(title: row.0, summary: row.1)
                                .preferenceClip(position(index: index, count: infoRows.count))
                        }
                    }

                    if auth.isLoggedIn {
                        worksGroup
                    }

                    webLoginGroup

                    SettingsGroup(title: "Refresh Token") {
                        ArrowRow(
                            title: I18n.t("导出 Token"),
                            summary: I18n.t("看一眼或者复制走，只给自己的设备用喵")
                        ) {
                            router.push(.tokenExport)
                        }
                        .preferenceClip(.first)

                        ArrowRow(
                            title: I18n.t("换一枚新凭证"),
                            summary: I18n.t("觉得令牌旧了、不太好使，就点这里重拿一枚喵")
                        ) {
                            renew()
                        }
                        .preferenceClip(.last)
                    }

                    if busy {
                        Text(I18n.t("正在更新凭证，稍等一下喵…"))
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                    } else if !status.isEmpty {
                        Text(status)
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }

                    SettingsGroup(title: "pixiv") {
                        ArrowRow(title: I18n.t("在浏览器打开账号主页"), summary: "pixiv.net/users/\(auth.userId)") {
                            if let url = URL(string: PixivUrls.userPage(auth.userId)) {
                                WebBrowserPolicy.openExternal(url)
                            }
                        }
                        .preferenceClip(.single)
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: I18n.t("账号"),
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: "\(auth.isLoggedIn)|\(auth.userId)") {
            await web.refreshState()
            works = []
            guard auth.isLoggedIn, auth.userId > 0 else {
                worksLoading = false
                return
            }
            worksLoading = true
            let loaded = await PixivRepository.shared.userIllusts(userId: auth.userId)
            guard !Task.isCancelled else { return }
            works = Array(ContentFilter.visible(loaded).prefix(8))
            worksLoading = false
        }
    }

    /// 应用内网页登录态：评论、贴纸、云端追更、账号 R-18 同步都依赖它。
    @ViewBuilder
    private var webLoginGroup: some View {
        SettingsGroup(title: I18n.t("网页登录态")) {
            BasicRow(title: I18n.t("当前状态"), summary: web.refreshing ? I18n.t("检查中…") : web.state.label)
                .preferenceClip(.first)

            ArrowRow(
                title: web.state.isUsable ? I18n.t("重新网页登录") : I18n.t("进行应用内网页登录"),
                summary: I18n.t("评论、贴纸、云端追更、R-18 账号同步需要网页登录态喵")
            ) {
                router.push(.login)
            }
            .preferenceClip(.middle)

            ArrowRow(title: I18n.t("刷新网页登录态"), summary: I18n.t("重新检查 Cookie 是否有效喵")) {
                Task { await web.refreshState() }
            }
            .preferenceClip(.last)
        }
    }

    /// 我的作品：从「我的」资料卡移入账号页，点进去才加载展示；点缩略图进详情。
    @ViewBuilder
    private var worksGroup: some View {
        SettingsGroup(title: I18n.t("我的作品")) {
            if worksLoading {
                HStack {
                    Spacer(minLength: 0)
                    ProgressView()
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 24)
            } else if works.isEmpty {
                BasicRow(title: I18n.t("还没有公开的插画作品"))
                    .preferenceClip(.single)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(works) { work in
                            Button {
                                Haptics.shared.impact(.light)
                                router.pushDetail(work)
                            } label: {
                                RemoteImage(url: work.coverUrl, contentMode: .fill) {
                                    colors.surfaceVariant
                                }
                                .frame(width: 96, height: 132)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                }
            }
        }
    }

    private func position(index: Int, count: Int) -> RowPosition {
        if count <= 1 { return .single }
        if index == 0 { return .first }
        if index == count - 1 { return .last }
        return .middle
    }

    private func renew() {
        if busy || !auth.isLoggedIn { return }
        busy = true
        status = ""
        Task {
            let result = await auth.refreshAccount()
            busy = false
            switch result {
            case .success:
                status = I18n.t("换好了，新凭证收着")
            case .failure:
                status = I18n.t("没换成，旧的还能用")
            }
        }
    }
}

/// Refresh Token 导出 / 登录页（对应原版 `TokenScreen`）。
@MainActor
struct TokenScreen: View {
    let export: Bool

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var auth = AuthManager.shared
    @State private var text = ""
    @State private var visible = false
    @State private var busy = false
    @State private var message = ""
    @State private var scrollOffset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    SettingsGroup(title: "Refresh Token") {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(export
                                 ? I18n.t("拿着这枚令牌就能进，别给陌生人，也别粘到可疑的地方喵")
                                 : I18n.t("把令牌贴进来就行，不用开网页喵"))
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .fixedSize(horizontal: false, vertical: true)

                            if export {
                                exportContent
                            } else {
                                loginContent
                            }

                            if !message.isEmpty {
                                Text(message)
                                    .font(.system(size: 12))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(16)
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: export ? I18n.t("导出 Token") : I18n.t("使用 Refresh Token 登录"),
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .onDisappear {
            if export {
                text = ""
                visible = false
            }
        }
    }

    @ViewBuilder
    private var exportContent: some View {
        Text(visible ? text : "••••••••••••••••••••••••")
            .font(.system(size: 14, design: .monospaced))
            .foregroundStyle(colors.onSurface)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .textSelection(.enabled)

        HStack(spacing: 10) {
            FlatTextButton(text: visible ? I18n.t("隐藏") : I18n.t("查看"), fullWidth: true) {
                if visible {
                    visible = false
                    text = ""
                } else {
                    let secret = auth.exportRefreshToken()
                    if secret.isEmpty {
                        message = I18n.t("令牌不可用，请重新登录")
                    } else {
                        text = secret
                        visible = true
                        message = ""
                    }
                }
            }
            FlatTextButton(text: I18n.t("复制"), primary: true, fullWidth: true) {
                let secret = auth.exportRefreshToken()
                if secret.isEmpty {
                    message = I18n.t("令牌不可用，请重新登录")
                } else {
                    UIPasteboard.general.string = secret
                    message = I18n.t("复制好了，收好别弄丢喵")
                    text = ""
                    visible = false
                }
            }
        }
    }

    @ViewBuilder
    private var loginContent: some View {
        ZStack(alignment: .trailing) {
            Group {
                if visible {
                    TextField("Refresh Token", text: $text)
                } else {
                    SecureField("Refresh Token", text: $text)
                }
            }
            .font(.system(size: 15))
            .foregroundStyle(colors.onSurface)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .disabled(busy)
            .padding(.trailing, 40)

            Button {
                visible.toggle()
            } label: {
                Image(systemName: visible ? "eye.slash" : "eye")
                    .font(.system(size: 15))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(busy)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(colors.surfaceContainer)
        )

        FlatTextButton(
            text: busy ? I18n.t("登录中…") : I18n.t("登录"),
            primary: true,
            enabled: !busy,
            fullWidth: true
        ) {
            login()
        }
    }

    private func login() {
        guard !busy else { return }
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, !input.contains(where: { $0.isWhitespace }) else {
            message = I18n.t("请输入完整的 Refresh Token")
            return
        }
        busy = true
        visible = false
        message = ""
        Task {
            let result = await auth.loginWithRefreshToken(input)
            busy = false
            switch result {
            case .success:
                text = ""
                message = ""
                Haptics.shared.success()
                router.popToRoot()
            case .failure:
                message = I18n.t("登录失败，请检查令牌和网络")
            }
        }
    }
}
