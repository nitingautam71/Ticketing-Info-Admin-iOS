import SwiftUI

/// Hosts a web-backed admin module.
///
/// Renamed from `GenericModuleView`. Changes from the audited version:
///
/// * **Real error and retry states.** Twelve navigation destinations routed here,
///   and all twelve failed identically and silently — `didFail` set
///   `isLoading = false` and left a blank white view. (Audit M-16.)
/// * **Dead branch removed.** The old `else` arm rendered "Module unavailable
///   offline" when `URL(string:)` returned nil, which it never can for these
///   string literals. Unreachable code that read as offline handling. (Audit M-4.)
/// * **Offline detection is real**, via `NetworkMonitor`, rather than inferred
///   from a URL that always parses.
public struct WebModuleView: View {

    public let title: String
    public let modulePath: String

    @StateObject private var webModel = WebViewModel()
    @ObservedObject private var network = NetworkMonitor.shared
    @EnvironmentObject private var authService: AuthenticationService

    public init(title: String, modulePath: String) {
        self.title = title
        self.modulePath = modulePath
    }

    private var moduleURL: URL {
        AppConfiguration.baseURL.appendingPathComponent(modulePath)
    }

    public var body: some View {
        VStack(spacing: 0) {
            OfflineBanner()

            if webModel.isLoading {
                ProgressView(value: webModel.estimatedProgress)
                    .progressViewStyle(.linear)
                    .tint(.orange)
                    .accessibilityLabel("Loading \(title)")
                    .accessibilityValue("\(Int(webModel.estimatedProgress * 100)) percent")
            }

            ZStack {
                SecureWebView(url: moduleURL, model: webModel)
                    .opacity(webModel.loadError == nil ? 1 : 0)
                    .accessibilityHidden(webModel.loadError != nil)

                if let error = webModel.loadError {
                    ScrollView {
                        ErrorStateView(
                            message: error,
                            isRetryable: true,
                            retryAction: { webModel.requestReload() }
                        )
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                } else if !network.isConnected && network.hasDeterminedInitialState {
                    ScrollView {
                        EmptyStateView(
                            title: "You're offline",
                            message: "\(title) needs a connection to load. It will retry when you're back online.",
                            symbolName: "wifi.slash"
                        )
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    webModel.requestReload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("Reload \(title)")
                .disabled(webModel.isLoading)
            }
        }
        .onChange(of: network.isConnected) { wasConnected, isConnected in
            // Auto-retry once connectivity returns, rather than leaving the user
            // on a stale error with no indication it might now work.
            if !wasConnected && isConnected && webModel.loadError != nil {
                webModel.requestReload()
            }
        }
        .onAppear { authService.recordActivity() }
    }
}
