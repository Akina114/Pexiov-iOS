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
        let email = info.maskedEmail.isEmpty ? L10n.accountNotProvided : info.maskedEmail
        let verified: String
        switch info.verified {
        case true: verified = L10n.accountVerified
        case false: verified = L10n.accountNotVerified
        case nil: verified = L10n.accountUnknown
        }
        let rating: String
        switch info.rating {
        case 0: rating = L10n.accountAllAges
        case 1: rating = "R-18"
        case 2: rating = "R-18G"
        default: rating = L10n.accountUnknown
        }
        let method: String
        switch info.method {
        case "web": method = L10n.accountWebSignIn
        case "token": method = "Refresh Token"
        case "": method = L10n.accountUnknown
        default: method = info.method
        }
        let premium: String
        if info.premium == true || auth.isPremium {
            premium = L10n.accountPixivPremium
        } else if info.premium == false {
            premium = L10n.accountFreeUser
        } else {
            premium = L10n.accountUnknown
        }
        let expires: String
        if info.expiresAt > 0 {
            let date = Date(timeIntervalSince1970: Double(info.expiresAt) / 1000)
            expires = AppFormat.dateTime(date)
        } else {
            expires = L10n.accountUnknown
        }
        return [
            (L10n.accountDisplayName, auth.userName.isEmpty ? "-" : auth.userName),
            (L10n.accountUsername, info.handle.isEmpty ? "-" : "@\(info.handle)"),
            ("UID", String(auth.userId)),
            (L10n.accountEmail, email),
            (L10n.accountEmailVerification, verified),
            (L10n.accountContentRating, rating),
            (L10n.accountMembership, premium),
            (L10n.accountSignInMethod, method),
            (L10n.accountCredentialExpires, expires),
        ]
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    ScrollOffsetReporter()
                    SettingsGroup(title: L10n.accountAccountDetails) {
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
                            title: L10n.accountExportToken,
                            summary: L10n.accountPeekOrCopyItFor
                        ) {
                            router.push(.tokenExport)
                        }
                        .preferenceClip(.first)

                        ArrowRow(
                            title: L10n.accountFetchAFreshCredential,
                            summary: L10n.accountIfTheTokenFeelsStale
                        ) {
                            renew()
                        }
                        .preferenceClip(.last)
                    }

                    if busy {
                        Text(L10n.accountSwappingTheCredential)
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                    } else if !status.isEmpty {
                        Text(status)
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }

                    SettingsGroup(title: "pixiv") {
                        ArrowRow(title: L10n.accountOpenProfileInBrowser, summary: "pixiv.net/users/\(auth.userId)") {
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
                title: L10n.accountAccount,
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
        SettingsGroup(title: L10n.accountWebLoginState) {
            BasicRow(title: L10n.accountCurrentStatus, summary: web.refreshing ? L10n.commonChecking : web.state.label)
                .preferenceClip(.first)

            ArrowRow(
                title: web.state.isUsable ? L10n.accountSignInViaWebAgain : L10n.accountSignInViaInApp,
                summary: L10n.accountCommentsStampsCloudFollowingAnd
            ) {
                router.push(.login)
            }
            .preferenceClip(.middle)

            ArrowRow(title: L10n.accountRefreshWebLoginState, summary: L10n.accountRecheckWhetherTheCookieIs) {
                Task { await web.refreshState() }
            }
            .preferenceClip(.last)
        }
    }

    /// 我的作品：从「我的」资料卡移入账号页，点进去才加载展示；点缩略图进详情。
    @ViewBuilder
    private var worksGroup: some View {
        SettingsGroup(title: L10n.accountMyWorks) {
            if worksLoading {
                HStack {
                    Spacer(minLength: 0)
                    ProgressView()
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 24)
            } else if works.isEmpty {
                BasicRow(title: L10n.accountNoPublicIllustrationsYet)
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
                status = L10n.accountSwappedNewCredentialInPlace
            case .failure:
                status = L10n.accountSwapFailedTheOldOne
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
                                 ? L10n.accountThisTokenGetsYouIn
                                 : L10n.accountJustPasteTheTokenNo)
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
                title: export ? L10n.accountExportToken : L10n.accountSignInWithARefresh,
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
            FlatTextButton(text: visible ? L10n.accountHide : L10n.accountShow, fullWidth: true) {
                if visible {
                    visible = false
                    text = ""
                } else {
                    let secret = auth.exportRefreshToken()
                    if secret.isEmpty {
                        message = L10n.accountTokenUnavailableSignInAgain
                    } else {
                        text = secret
                        visible = true
                        message = ""
                    }
                }
            }
            FlatTextButton(text: L10n.accountCopy, primary: true, fullWidth: true) {
                let secret = auth.exportRefreshToken()
                if secret.isEmpty {
                    message = L10n.accountTokenUnavailableSignInAgain
                } else {
                    UIPasteboard.general.string = secret
                    message = L10n.accountCopiedPutItSomewhereSafe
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
            text: busy ? L10n.accountSigningIn : L10n.commonSignIn2,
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
            message = L10n.accountEnterTheCompleteRefreshToken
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
                message = L10n.accountSignInFailedCheckYour
            }
        }
    }
}
