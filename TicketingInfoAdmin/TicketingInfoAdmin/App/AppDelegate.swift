import os
import UIKit
import UserNotifications

public final class AppDelegate: NSObject, UIApplicationDelegate {

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "org.ticketing-info.admin",
        category: "AppDelegate"
    )

    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Notification permission is no longer requested at launch.
        //
        // The audited delegate fired the system prompt immediately on first
        // launch, before the user had seen a single screen or had any idea what
        // the app would notify them about — the classic way to get a permanent
        // denial. It is now requested contextually; see
        // `PushNotificationManager.requestAuthorization`.
        UNUserNotificationCenter.current().delegate = PushNotificationManager.shared
        return true
    }

    // MARK: - Remote notifications

    public func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()

        // The audited implementation printed the token and did nothing else, so
        // no backend could ever address this device and push was non-functional
        // in its entirety. It also leaked the token into the unified log in
        // Release builds. (Audit H-5, H-6.)
        Self.logger.info("Registered for remote notifications")

        Task {
            await PushNotificationManager.shared.registerDeviceToken(token)
        }
    }

    public func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        Self.logger.error(
            "Remote notification registration failed: \(error.localizedDescription, privacy: .public)"
        )
    }

    public func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any]
    ) async -> UIBackgroundFetchResult {
        // Silent pushes land here. Payload contents are never logged.
        Self.logger.debug("Received remote notification")
        return .noData
    }
}
