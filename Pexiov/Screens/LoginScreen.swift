import SwiftUI
import WebKit
import PexiovCore

/// 登录页：默认使用应用内 WKWebView 走 pixiv 官方 OAuth PKCE 登录。
/// 与旧的系统浏览器授权相比，应用内登录会同时把 pixiv 网页 Cookie 保存到本机，
/// 供评论/贴纸/云端追更/R-18 账号同步等网页接口使用。
/// 失败时仍可退回系统浏览器授权或 Refresh Token 登录（这两条路径只拿 App 令牌，不种网页 Cookie）。
@MainActor
struct LoginScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var auth = AuthManager.shared
    @State private var loginURL: URL?
    @State private var reloadKey = UUID()
    @State private var loaded = false
    @State private var loadError: String?
    @State private var status = ""
    @State private var exchanging = false
    @State private var browserWorking = false
    @State private var active = true
    @State private var webViewSuspended = false
    @State private var prepareGeneration: UInt64 = 0

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                ZStack {
                    if let loginURL {
                        PixivLoginWebView(
                            url: loginURL,
                            suspended: webViewSuspended || !active,
                            onCode: { code, webView in
                                handleCode(code, webView: webView)
                            },
                            onFinish: {
                                if !exchanging, loadError == nil { loaded = true }
                            },
                            onError: { message in
                                guard !exchanging else { return }
                                loaded = false
                                loadError = message.isEmpty ? L10n.authFailedToLoadLoginPage : message
                            }
                        )
                        .id(reloadKey)
                        .opacity(loaded && loadError == nil && !exchanging && !browserWorking ? 1 : 0)
                    }
                    if !loaded || loadError != nil || exchanging || browserWorking {
                        overlay
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            active = true
            if loginURL == nil { prepareLogin() }
        }
        .onDisappear {
            active = false
            webViewSuspended = true
            prepareGeneration &+= 1
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                Haptics.shared.impact(.light)
                router.pop()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.commonClose)

            Text(L10n.authSignInToPixiv)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button {
                browserLogin()
            } label: {
                Text(browserWorking ? L10n.authPleaseWait : L10n.authBrowserLogin)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(colors.primary)
                    .padding(.horizontal, 8)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)
            .disabled(browserWorking || exchanging)
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var overlay: some View {
        VStack(spacing: 16) {
            if let loadError {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(colors.error)
                Text(L10n.authSignInFailedPleaseTry)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                Text(loadError)
                    .font(.system(size: 13))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)
                VStack(spacing: 10) {
                    FlatTextButton(text: L10n.authReloadLoginPage, primary: true, fullWidth: true) {
                        prepareLogin()
                    }
                    FlatTextButton(text: browserWorking ? L10n.authPleaseWait : L10n.authUseBrowserLoginInstead, fullWidth: true) {
                        browserLogin()
                    }
                    .disabled(browserWorking)
                    FlatTextButton(text: L10n.authSignInWithRefreshToken, fullWidth: true) {
                        router.push(.tokenLogin)
                    }
                }
                .frame(maxWidth: 320)
                Text(L10n.authBrowserLoginAndRefreshToken)
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            } else {
                ProgressView()
                Text(status.isEmpty ? L10n.authOpeningPixivSignInPage : status)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(colors.onSurface)
                    .multilineTextAlignment(.center)
                Text(L10n.authWebLoginStateWillBe)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.pageBackground)
    }

    private func prepareLogin() {
        loadError = nil
        loaded = false
        exchanging = false
        webViewSuspended = false
        status = L10n.authOpeningPixivSignInPage
        prepareGeneration &+= 1
        let generation = prepareGeneration
        loginURL = nil
        reloadKey = UUID()
        Task { @MainActor in
            // 重新网页登录前清掉上一账号的网页 Cookie / CSRF / WK Cookie 仓库，避免旧 Cookie 残留。
            await PixivWebSession.shared.clear()
            guard active, generation == prepareGeneration else { return }
            let raw = AuthManager.shared.buildLoginUrl()
            loginURL = URL(string: raw)
            reloadKey = UUID()
        }
    }

    private func handleCode(_ code: String, webView: WKWebView) {
        guard !exchanging, !browserWorking else { return }
        exchanging = true
        loaded = false
        loadError = nil
        status = L10n.authExchangingToken
        Task { @MainActor in
            let result = await AuthManager.shared.exchangeCode(code)
            guard active else { return }
            switch result {
            case .success:
                status = L10n.authSignedIn
                await PixivWebSession.shared.syncCookies(from: webView)
                guard active else { return }
                exchanging = false
                Haptics.shared.success()
                router.pop()
            case .failure(let error):
                guard active else { return }
                exchanging = false
                let reason = (error as? PixivError)?.message ?? error.localizedDescription
                loadError = reason.isEmpty ? L10n.authSignInFailedPleaseTry : reason
                status = ""
            }
        }
    }

    private func browserLogin() {
        guard !browserWorking, !exchanging else { return }
        browserWorking = true
        webViewSuspended = true
        loadError = nil
        status = L10n.authSystemBrowserOpenedYouWill
        Task { @MainActor in
            let result = await AuthManager.shared.login()
            guard active else { return }
            browserWorking = false
            switch result {
            case .success:
                Haptics.shared.success()
                router.pop()
            case .failure(let error):
                let reason = (error as? PixivError)?.message ?? error.localizedDescription
                loadError = reason.isEmpty ? L10n.authSignInFailedPleaseTry : reason
                status = ""
                // 浏览器登录失败后恢复应用内 WebView（重建实例并恢复 delegate）。
                prepareLogin()
            }
        }
    }
}

/// 应用内登录 WebView：只允许 http(s) 导航，截获 `pixiv://` 回调后交给页面换令牌。
@MainActor
private struct PixivLoginWebView: UIViewRepresentable {
    let url: URL
    let suspended: Bool
    let onCode: (String, WKWebView) -> Void
    let onFinish: () -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        context.coordinator.lastURL = url
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if suspended {
            if webView.navigationDelegate != nil {
                webView.stopLoading()
                webView.navigationDelegate = nil
                context.coordinator.lastURL = nil
            }
            return
        }
        if webView.navigationDelegate == nil {
            webView.navigationDelegate = context.coordinator
        }
        if context.coordinator.lastURL != url {
            context.coordinator.lastURL = url
            webView.load(URLRequest(url: url))
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.navigationDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: PixivLoginWebView
        var lastURL: URL?

        init(_ parent: PixivLoginWebView) {
            self.parent = parent
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            guard let target = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let scheme = target.scheme?.lowercased() ?? ""
            if scheme == AuthCore.callbackScheme {
                if let code = AuthCore.extractCode(from: target), !code.isEmpty {
                    parent.onCode(code, webView)
                } else {
                    parent.onError(L10n.authNoAuthorizationCodeInLogin)
                }
                decisionHandler(.cancel)
                return
            }
            guard scheme == "https" || scheme == "http" else {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.onFinish()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            let ns = error as NSError
            guard ns.code != NSURLErrorCancelled else { return }
            parent.onError(error.localizedDescription)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            let ns = error as NSError
            guard ns.code != NSURLErrorCancelled else { return }
            parent.onError(error.localizedDescription)
        }
    }
}
