import os
import SwiftUI
import WebKit

/// The admin console.
///
/// This is the app's primary screen. It hosts the real web admin panel at
/// `ticketing-info.org/admin` rather than reimplementing it natively.
///
/// **Why the panel and not the native screens.** The native dashboard, leads and
/// bookings views expect a JSON admin API with bearer tokens, refresh tokens and
/// a user object with roles. The backend has none of that: it exposes a single
/// shared password at `POST /api/admin/login` which sets an httpOnly
/// `admin_session` cookie, and gates ~20 server-rendered pages behind it. Those
/// two designs cannot be reconciled without changing the backend, and the panel
/// already covers far more surface than the native screens do.
///
/// Authentication therefore happens where it actually can: in the panel, against
/// the live server. The app never sees or stores the password — the cookie is set
/// by the server and held by WebKit.
struct AdminPanelView: View {

    @StateObject private var webModel = WebViewModel()
    @ObservedObject private var network = NetworkMonitor.shared

    /// Drives navigation. `SecureWebView` reloads only when this differs from
    /// what it last loaded, so assigning it is how sign-out navigates without
    /// fighting the user's own in-page navigation.
    @State private var currentURL = AppConfiguration.adminPanelURL
    @State private var isSigningOut = false
    @State private var showSignOutConfirmation = false

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "org.ticketing-info.admin",
        category: "AdminPanel"
    )

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                OfflineBanner()

                if webModel.isLoading {
                    ProgressView(value: webModel.estimatedProgress)
                        .progressViewStyle(.linear)
                        .tint(.orange)
                        .accessibilityLabel("Loading the admin panel")
                        .accessibilityValue("\(Int(webModel.estimatedProgress * 100)) percent")
                }

                ZStack {
                    SecureWebView(
                        url: currentURL,
                        model: webModel,
                        // The cookie is the session; an ephemeral store would
                        // demand the password again on every cold launch.
                        persistsSession: true
                    )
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
                                message: "The admin panel needs a connection. It will retry when you're back online.",
                                symbolName: "wifi.slash"
                            )
                        }
                        .background(Color(uiColor: .systemGroupedBackground))
                    }
                }
            }
            .navigationTitle(webModel.title ?? "Admin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSignOutConfirmation = true
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                    }
                    .accessibilityLabel("Sign out")
                    .accessibilityIdentifier("adminPanel.signOut")
                    .disabled(isSigningOut)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        webModel.requestReload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Reload the admin panel")
                    .accessibilityIdentifier("adminPanel.reload")
                    .disabled(webModel.isLoading)
                }
            }
            .confirmationDialog(
                "Sign out of the admin panel?",
                isPresented: $showSignOutConfirmation,
                titleVisibility: .visible
            ) {
                Button("Sign out", role: .destructive) {
                    Task { await signOut() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You'll need your admin password to sign back in.")
            }
        }
        .onChange(of: network.isConnected) { wasConnected, isConnected in
            if !wasConnected && isConnected && webModel.loadError != nil {
                webModel.requestReload()
            }
        }
    }

    // MARK: - Sign out

    /// Navigates to `/admin/logout` so the server clears the cookie, then wipes
    /// the local store so nothing is recoverable from the container.
    ///
    /// - Note: This ends the session on *this device*. It does not revoke
    ///   anything server-side — the backend's session token is a static hash of
    ///   the shared admin password with no server-side record, so it cannot be
    ///   revoked short of changing that password. See
    ///   `AppConfiguration.adminLogoutPath`.
    private func signOut() async {
        isSigningOut = true
        defer { isSigningOut = false }

        // Server first, while the cookie is still attached, so the response can
        // expire it. Then clear locally regardless of whether that request
        // succeeded — a failed network call must not leave a live session.
        currentURL = AppConfiguration.adminLogoutURL

        // Let the logout navigation commit before the store is torn out from
        // under it. Without this the request can be cancelled mid-flight and the
        // cookie is only ever cleared locally.
        try? await Task.sleep(for: .seconds(1))

        await AuthenticationService.clearWebViewData()
        await WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
            modifiedSince: .distantPast
        )

        Self.logger.info("Admin panel session cleared on this device")

        // Back to the panel, which now redirects to the login page.
        currentURL = AppConfiguration.adminPanelURL
        webModel.requestReload()
    }
}
