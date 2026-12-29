import SwiftUI
import WebKit
import PexiovCore

/// 应用内网页容器：FANBOX / BOOTH / pixiv 网页留在应用内打开，
/// 与网页登录共享默认 WKWebsiteDataStore 的 Cookie；登录、支付、订阅等动作交系统浏览器。
@MainActor
final class WebBrowserController {
    weak var webView: WKWebView?

    func reload() {
        webView?.reload()
    }
}

@MainActor
struct WebBrowserScreen: View {
    let url: URL

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @State private var controller = WebBrowserController()
    @State private var loading = true
    @State private var failed: String?
    @State private var currentURL: URL

    init(url: URL) {
        self.url = url
        _currentURL = State(initialValue: url)
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                ZStack {
                    WebBrowserView(
                        url: currentURL,
                        controller: controller,
                        onURLChange: { next in
                            currentURL = next
                        },
                        onStart: {
                            loading = true
                            failed = nil
                        },
                        onFinish: {
                            loading = false
                        },
                        onError: { message in
                            loading = false
                            failed = message
                        },
                        onExternal: { target in
                            WebBrowserPolicy.openExternal(target)
                        }
                    )

                    if loading && failed == nil {
                        ProgressView()
                            .padding(16)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    if let failure = failed {
                        failureOverlay(failure)
                    }
                }
            }
        }
    }

    private func failureOverlay(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(colors.onSurfaceVariant)
            Text(L10n.webFailedToLoadWebPage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(colors.onSurface)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(colors.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            HStack(spacing: 10) {
                FlatTextButton(text: L10n.webReload, primary: true, fullWidth: true) {
                    failed = nil
                    loading = true
                    controller.reload()
                }
                FlatTextButton(text: L10n.commonOpenInBrowser, fullWidth: true) {
                    WebBrowserPolicy.openExternal(currentURL)
                }
            }
            .frame(maxWidth: 300)
        }
        .padding(24)
        .background(colors.pageBackground)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                Haptics.shared.impact(.light)
                router.pop()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.commonClose)

            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.webInAppWeb)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                Text(currentURL.host ?? currentURL.absoluteString)
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                WebBrowserPolicy.openExternal(currentURL)
            } label: {
                Image(systemName: "safari")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(colors.primary)
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.commonOpenInBrowser)
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}

@MainActor
private struct WebBrowserView: UIViewRepresentable {
    let url: URL
    let controller: WebBrowserController
    let onURLChange: (URL) -> Void
    let onStart: () -> Void
    let onFinish: () -> Void
    let onError: (String) -> Void
    let onExternal: (URL) -> Void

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
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        controller.webView = webView
        context.coordinator.lastURL = url
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastURL == url { return }
        if webView.url == url {
            // didCommit/didFinish 回写 currentURL 后避免重复 load 同一地址。
            context.coordinator.lastURL = url
            return
        }
        context.coordinator.lastURL = url
        webView.load(URLRequest(url: url))
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.cookieSyncTask?.cancel()
        coordinator.cookieSyncTask = nil
        uiView.stopLoading()
        uiView.navigationDelegate = nil
        uiView.uiDelegate = nil
        if coordinator.parent.controller.webView === uiView {
            coordinator.parent.controller.webView = nil
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var parent: WebBrowserView
        var lastURL: URL?
        var cookieSyncTask: Task<Void, Never>?

        init(_ parent: WebBrowserView) {
            self.parent = parent
        }

        private func handlePolicy(_ url: URL) -> WKNavigationActionPolicy {
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == "about" {
                return url.absoluteString.lowercased() == "about:blank" ? .allow : .cancel
            }
            if scheme == "javascript" || scheme == "data" || scheme == "blob" {
                return .cancel
            }
            if scheme != "http" && scheme != "https" {
                if scheme == "mailto" || scheme == "tel" {
                    parent.onExternal(url)
                }
                return .cancel
            }
            guard WebBrowserPolicy.shouldOpenInApp(url) else {
                parent.onExternal(url)
                return .cancel
            }
            return .allow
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
            if navigationAction.shouldPerformDownload {
                parent.onExternal(target)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(handlePolicy(target))
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void
        ) {
            if !navigationResponse.canShowMIMEType, let target = navigationResponse.response.url {
                // 二进制下载 / 附件交给系统浏览器处理，避免 WebView 显示空白页。
                parent.onExternal(target)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            parent.onStart()
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            if let url = webView.url {
                lastURL = url
                parent.onURLChange(url)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if let url = webView.url {
                lastURL = url
                parent.onURLChange(url)
                if let host = url.host, PixivWebSession.isPixivDomain(host) {
                    cookieSyncTask?.cancel()
                    cookieSyncTask = Task { @MainActor [weak webView] in
                        guard let webView, !Task.isCancelled else { return }
                        await PixivWebSession.shared.syncCookies(from: webView)
                    }
                }
            }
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

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let target = navigationAction.request.url {
                if handlePolicy(target) == .allow {
                    webView.load(URLRequest(url: target))
                }
            }
            return nil
        }
    }
}
