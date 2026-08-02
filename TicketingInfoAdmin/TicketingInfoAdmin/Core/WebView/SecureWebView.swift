import SwiftUI
import WebKit
import Combine

public struct SecureWebView: UIViewRepresentable {
    public let url: URL
    @Binding public var isLoading: Bool
    @Binding public var canGoBack: Bool
    @Binding public var canGoForward: Bool
    public var onTitleReceived: ((String) -> Void)? = nil

    public init(
        url: URL,
        isLoading: Binding<Bool>,
        canGoBack: Binding<Bool>,
        canGoForward: Binding<Bool>,
        onTitleReceived: ((String) -> Void)? = nil
    ) {
        self.url = url
        self._isLoading = isLoading
        self._canGoBack = canGoBack
        self._canGoForward = canGoForward
        self.onTitleReceived = onTitleReceived
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true

        // Pull to refresh support
        let refreshControl = UIRefreshControl()
        refreshControl.addTarget(context.coordinator, action: #selector(Coordinator.handleRefresh(_:)), for: .valueChanged)
        webView.scrollView.addSubview(refreshControl)

        // Inject session cookies into WebView
        if let token = KeychainManager.shared.readString(key: "admin_auth_token") {
            let cookie = HTTPCookie(properties: [
                .domain: "www.ticketing-info.org",
                .path: "/",
                .name: "ti_admin_session",
                .value: token,
                .secure: "TRUE"
            ])
            if let c = cookie {
                webView.configuration.websiteDataStore.httpCookieStore.setCookie(c)
            }
        }

        let request = URLRequest(url: url)
        webView.load(request)
        return webView
    }

    public func updateUIView(_ uiView: WKWebView, context: Context) {
        if uiView.url != url && !isLoading {
            uiView.load(URLRequest(url: url))
        }
    }

    public class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var parent: SecureWebView

        init(_ parent: SecureWebView) {
            self.parent = parent
        }

        @objc func handleRefresh(_ sender: UIRefreshControl) {
            sender.endRefreshing()
            // Parent view webview refresh action
        }

        public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.isLoading = true
            }
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.canGoBack = webView.canGoBack
                self.parent.canGoForward = webView.canGoForward
                if let title = webView.title {
                    self.parent.onTitleReceived?(title)
                }
            }
        }

        public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
            }
        }

        public func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }
    }
}
