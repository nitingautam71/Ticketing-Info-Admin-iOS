import SwiftUI

@main
struct TicketingInfoAdminApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var authService: AuthenticationService

    init() {
        // `AuthenticationService` and `PrivacyScreenManager` are @MainActor, but a
        // SwiftUI `App`'s init is nonisolated — so `= AuthenticationService.shared`
        // as a stored-property default would not compile. `assumeIsolated` is
        // sound here because SwiftUI guarantees this init runs on the main thread.
        let service = MainActor.assumeIsolated { AuthenticationService.shared }
        _authService = StateObject(wrappedValue: service)

        // Installs the app-switcher privacy overlay before any window appears.
        // (Audit M-17.)
        MainActor.assumeIsolated {
            PrivacyScreenManager.shared.start()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(authService)
        }
    }
}

/// Root routing.
///
/// The audited version called `authService.checkStoredSession()` from `.onAppear`
/// on every appearance, on top of the call already made in the service's `init`.
/// Session restoration now happens once, in the service, and this view only
/// reflects the result — including a distinct restoring state so the login screen
/// does not flash before a valid session is recognised.
struct RootView: View {

    @EnvironmentObject private var authService: AuthenticationService

    var body: some View {
        Group {
            if authService.isRestoringSession {
                LaunchPlaceholderView()
            } else if authService.isAuthenticated {
                MainTabView()
            } else {
                LoginView()
            }
        }
        .animation(.easeInOut(duration: 0.2), value: authService.isAuthenticated)
    }
}

struct LaunchPlaceholderView: View {
    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.05, blue: 0.10)
                .ignoresSafeArea()
            ProgressView()
                .controlSize(.large)
                .tint(.orange)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Starting Ticketing-Info Admin")
    }
}
