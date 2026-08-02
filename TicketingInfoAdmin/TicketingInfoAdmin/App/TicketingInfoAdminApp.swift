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
/// Routes to the web admin panel behind a device-local lock.
///
/// The previous route — `LoginView` → `AuthenticationService` → `MainTabView` —
/// is retained in the codebase but no longer reachable, because it cannot
/// succeed. `AuthenticationService.login` throws `.backendNotConfigured` in
/// Release by design, and that guard is correct: the backend has no JSON auth
/// API to talk to. It authenticates with a single shared password at
/// `POST /api/admin/login` and replies with an httpOnly `admin_session` cookie —
/// no bearer token, no refresh token, no user object.
///
/// So authentication is delegated to the panel itself, where it happens against
/// the live server. Note what this deliberately does **not** do: set
/// `isBackendConfigured = true`. That flag still means "a JSON API exists", it is
/// still false, and the native path still refuses to fake a session.
struct RootView: View {

    @EnvironmentObject private var authService: AuthenticationService
    @StateObject private var lock = AppLockManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if lock.isUnlocked {
                AdminPanelView()
            } else {
                AppLockView(lock: lock)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: lock.isUnlocked)
        .onChange(of: scenePhase) { _, phase in
            // Re-lock on the way out, not on the way back: doing it on
            // `.active` would race the unlock prompt and immediately re-lock
            // the app the user just unlocked.
            if phase == .background {
                lock.lock()
            }
        }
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
