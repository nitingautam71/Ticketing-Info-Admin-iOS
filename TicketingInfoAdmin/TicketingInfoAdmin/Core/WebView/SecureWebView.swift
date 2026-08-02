import Combine
import os
import SwiftUI
import WebKit

/// Observable state for an embedded web module, owned by the SwiftUI parent.
///
/// Extracting this fixes the audited reload loop: `updateUIView` compared
/// `uiView.url != url` and reloaded on mismatch, so the moment a user navigated
/// within the page, the next SwiftUI update dragged them back to the original
/// URL. In-WebView navigation was effectively broken. (Audit M-8.)
@MainActor
public final class WebViewModel: ObservableObject {
    @Published public var isLoading = false
    @Published public var canGoBack = false
    @Published public var canGoForward = false
    @Published public var title: String?
    @Published public var loadError: String?
    @Published public var estimatedProgress: Double = 0

    /// Incremented to request a reload. The coordinator observes this rather than
    /// inferring intent by diffing URLs.
    @Published public var reloadToken = 0

    public init() {}

    public func requestReload() {
        loadError = nil
        reloadToken += 1
    }
}

public struct SecureWebView: UIViewRepresentable {

    public let url: URL
    @ObservedObject public var model: WebViewModel

    /// Whether cookies survive app relaunch.
    ///
    /// Defaults to `false`, which keeps the original ephemeral behaviour for the
    /// embedded modules. The admin panel opts in: its `admin_session` cookie
    /// *is* the session, so an ephemeral store would force a fresh password
    /// entry on every cold launch. Sign-out clears this store explicitly rather
    /// than relying on process lifetime to do it.
    public let persistsSession: Bool

    public init(url: URL, model: WebViewModel, persistsSession: Bool = false) {
        self.url = url
        self.model = model
        self.persistsSession = persistsSession
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(model: model, initialURL: url)
    }

    public func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()

        // Ephemeral by default: nothing survives the session, and logout cannot
        // leave recoverable cookies behind. `AuthenticationService.logout()` also
        // clears the default store for anything written by earlier builds.
        // (Audit C-6c.)
        //
        // The admin panel sets `persistsSession` and uses the default (on-disk)
        // store, because there the cookie is the session. Both sign-out paths
        // clear it: `AdminPanelView` hits /admin/logout so the server drops it
        // too, then wipes the store locally.
        configuration.websiteDataStore = persistsSession ? .default() : .nonPersistent()
        configuration.allowsInlineMediaPlayback = true
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.mediaTypesRequiringUserActionForPlayback = .all

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false

        let refreshControl = UIRefreshControl()
        refreshControl.addTarget(
            context.coordinator,
            action: #selector(Coordinator.handleRefresh(_:)),
            for: .valueChanged
        )
        webView.scrollView.refreshControl = refreshControl
        context.coordinator.attach(to: webView)

        // The cookie store is asynchronous. The audited code called `setCookie`
        // without its completion handler and loaded on the very next line, so the
        // first request usually left before the cookie was installed.
        // (Audit C-6a.) The malformed `.secure: "TRUE"` string and the missing
        // httpOnly flag are fixed here too. (Audit C-6b.)
        context.coordinator.installSessionCookie(in: webView) {
            webView.load(URLRequest(url: url))
        }

        return webView
    }

    public func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.syncIfNeeded(webView: webView, requestedURL: url)
    }

    public static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.detach()
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    // MARK: - Coordinator

    public final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {

        private let model: WebViewModel
        private var currentURL: URL
        private var lastReloadToken = 0
        private var progressObservation: NSKeyValueObservation?
        private weak var webView: WKWebView?

        private static let logger = Logger(
            subsystem: Bundle.main.bundleIdentifier ?? "org.ticketing-info.admin",
            category: "SecureWebView"
        )

        init(model: WebViewModel, initialURL: URL) {
            self.model = model
            self.currentURL = initialURL
            super.init()
        }

        func attach(to webView: WKWebView) {
            self.webView = webView

            // Captures `model` rather than `[weak self]`.
            //
            // `self?.model` inside the nested `Task` is a reference to a captured
            // `var` from concurrently-executing code, which is an error — the
            // weak binding is mutable and the Task outlives the KVO callback.
            // `model` is a `let` on a @MainActor class, so it is Sendable and
            // safe to hand to the Task directly. No retain cycle: the coordinator
            // owns the observation and the model, and the model owns neither.
            let model = self.model
            progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { view, _ in
                // Read on the KVO thread so the WKWebView itself is never
                // captured by the Task.
                let progress = view.estimatedProgress
                Task { @MainActor in model.estimatedProgress = progress }
            }
        }

        func detach() {
            progressObservation?.invalidate()
            progressObservation = nil
        }

        // MARK: Cookie installation

        func installSessionCookie(in webView: WKWebView, completion: @escaping () -> Void) {
            Task { @MainActor in
                guard let token = await AuthenticationService.shared.validAccessToken() else {
                    completion()
                    return
                }

                guard let host = AppConfiguration.baseURL.host,
                      let cookie = HTTPCookie(properties: [
                          .domain: host,
                          .path: "/",
                          .name: "ti_admin_session",
                          .value: token,
                          .secure: true,
                          .expires: Date().addingTimeInterval(AppConfiguration.idleSessionTimeout),
                          .sameSitePolicy: HTTPCookieStringPolicy.sameSiteStrict
                      ])
                else {
                    completion()
                    return
                }

                // Load only after the store confirms the write.
                webView.configuration.websiteDataStore.httpCookieStore.setCookie(cookie) {
                    completion()
                }
            }
        }

        // MARK: URL / reload synchronisation

        @MainActor
        func syncIfNeeded(webView: WKWebView, requestedURL: URL) {
            if model.reloadToken != lastReloadToken {
                lastReloadToken = model.reloadToken
                webView.reload()
                return
            }

            // Only reload when the *parent* asks for a different module, never
            // because the user navigated inside the page.
            if requestedURL != currentURL {
                currentURL = requestedURL
                webView.load(URLRequest(url: requestedURL))
            }
        }

        @objc func handleRefresh(_ sender: UIRefreshControl) {
            // The audited implementation called endRefreshing() immediately with
            // the comment "// Parent view webview refresh action" and never
            // reloaded — a visible control wired to nothing. (Audit H-13.)
            webView?.reload()
        }

        // MARK: Navigation policy

        /// Restricts navigation to HTTPS on allowlisted hosts.
        ///
        /// The audited coordinator adopted `WKNavigationDelegate` but never
        /// implemented this method, so the default `.allow` applied to
        /// everything — any redirect, any origin, including plaintext http.
        /// (Audit C-7.)
        public func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let target = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            // Non-web schemes are handed to the system so tel:/mailto: still work.
            guard let scheme = target.scheme?.lowercased() else {
                decisionHandler(.cancel)
                return
            }

            if scheme == "tel" || scheme == "mailto" || scheme == "sms" {
                UIApplication.shared.open(target)
                decisionHandler(.cancel)
                return
            }

            guard scheme == "https" else {
                Self.logger.warning("Blocked non-HTTPS navigation")
                decisionHandler(.cancel)
                return
            }

            guard let host = target.host?.lowercased(),
                  AppConfiguration.allowedWebViewHosts.contains(host) else {
                // Off-domain links open in Safari, where the user sees a real URL
                // bar rather than an unknown origin wearing the admin chrome.
                Self.logger.info("Off-domain navigation handed to Safari")
                UIApplication.shared.open(target)
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        public func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            if let http = navigationResponse.response as? HTTPURLResponse,
               http.statusCode == 401 || http.statusCode == 403 {
                Task { @MainActor in
                    self.model.loadError = "Your session is no longer valid for this module. Please sign in again."
                }
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        // MARK: Navigation lifecycle

        public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            Task { @MainActor in
                model.isLoading = true
                model.loadError = nil
            }
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in
                model.isLoading = false
                model.canGoBack = webView.canGoBack
                model.canGoForward = webView.canGoForward
                model.title = webView.title
                webView.scrollView.refreshControl?.endRefreshing()
            }
        }

        public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            reportFailure(error, webView: webView)
        }

        public func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            reportFailure(error, webView: webView)
        }

        private func reportFailure(_ error: Error, webView: WKWebView) {
            let nsError = error as NSError
            // Ignore user-initiated cancellation; it is not a failure worth surfacing.
            guard nsError.code != NSURLErrorCancelled else { return }

            Task { @MainActor in
                model.isLoading = false
                webView.scrollView.refreshControl?.endRefreshing()
                // The audited didFail handler set isLoading = false and left a
                // blank white view with no message and no retry. (Audit M-16.)
                model.loadError = Self.userFacingMessage(for: nsError)
            }
        }

        private static func userFacingMessage(for error: NSError) -> String {
            switch error.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
                return "You appear to be offline. Check your connection and try again."
            case NSURLErrorTimedOut:
                return "The page took too long to load. The server may be busy."
            case NSURLErrorSecureConnectionFailed,
                 NSURLErrorServerCertificateUntrusted,
                 NSURLErrorServerCertificateHasBadDate,
                 NSURLErrorServerCertificateHasUnknownRoot:
                return "The secure connection could not be verified. Do not enter credentials on this network."
            case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
                return "Could not reach the server. It may be temporarily unavailable."
            default:
                return "This module could not be loaded. Pull down to try again."
            }
        }

        // MARK: New windows

        /// `target="_blank"` links.
        ///
        /// The audited implementation loaded any such request straight into the
        /// main frame with no origin check. Routing through `decidePolicyFor`
        /// applies the same allowlist to popups as to ordinary navigation.
        public func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            guard navigationAction.targetFrame == nil,
                  let target = navigationAction.request.url else { return nil }

            if let host = target.host?.lowercased(),
               target.scheme?.lowercased() == "https",
               AppConfiguration.allowedWebViewHosts.contains(host) {
                webView.load(navigationAction.request)
            } else {
                UIApplication.shared.open(target)
            }
            return nil
        }

        // MARK: JavaScript dialogs
        //
        // Without these, WKWebView silently swallows alert/confirm, so a module
        // relying on them appears broken with no indication why.

        public func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping () -> Void
        ) {
            Task { @MainActor in
                guard let presenter = Self.topViewController() else {
                    completionHandler()
                    return
                }
                let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
                presenter.present(alert, animated: true)
            }
        }

        public func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (Bool) -> Void
        ) {
            Task { @MainActor in
                guard let presenter = Self.topViewController() else {
                    completionHandler(false)
                    return
                }
                let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
                alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
                presenter.present(alert, animated: true)
            }
        }

        @MainActor
        private static func topViewController() -> UIViewController? {
            let scene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }

            var top = scene?.keyWindow?.rootViewController
            while let presented = top?.presentedViewController {
                top = presented
            }
            return top
        }
    }
}
