import Foundation
import os
import UIKit
import UserNotifications

public enum AdminNotificationCategory: String, CaseIterable {
    case newLead = "NEW_LEAD"
    case newBooking = "NEW_BOOKING"
    case callClick = "CALL_CLICK"
    case serverOffline = "SERVER_OFFLINE"
    case securityAlert = "SECURITY_ALERT"
    case trafficSpike = "TRAFFIC_SPIKE"

    /// Where tapping a notification of this category should take the operator.
    var destination: NotificationDestination {
        switch self {
        case .newLead: return .leads
        case .newBooking: return .bookings
        case .callClick, .trafficSpike: return .liveMonitoring
        case .serverOffline, .securityAlert: return .dashboard
        }
    }
}

public enum NotificationDestination {
    case dashboard, liveMonitoring, leads, bookings
}

public final class PushNotificationManager: NSObject, UNUserNotificationCenterDelegate {

    public static let shared = PushNotificationManager()

    /// Set when a notification is tapped, so the UI can route to the right tab.
    /// The audited handler printed the payload and left a comment reading
    /// "// Dispatch deep link navigation to specific Admin Module" — the routing
    /// was never implemented. (Audit §10.)
    @MainActor
    public private(set) var pendingDestination: NotificationDestination?

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "org.ticketing-info.admin",
        category: "PushNotifications"
    )

    private override init() {
        super.init()
    }

    // MARK: - Authorization

    /// Requests notification permission.
    ///
    /// `.criticalAlert` has been removed from the options. It requires the
    /// `com.apple.developer.usernotifications.critical-alerts` entitlement, which
    /// Apple grants only on special request and which this app does not have —
    /// so requesting it was silently ignored at runtime. (Audit H-7.)
    ///
    /// Call this at a moment when the operator understands what they will be
    /// notified about, not at first launch.
    public func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        do {
            let granted = try await center.requestAuthorization(
                options: [.alert, .sound, .badge]
            )

            if granted {
                registerCategories()
                await MainActor.run {
                    UIApplication.shared.registerForRemoteNotifications()
                }
            }

            Self.logger.info("Notification authorization granted: \(granted, privacy: .public)")
            return granted
        } catch {
            Self.logger.error(
                "Notification authorization failed: \(error.localizedDescription, privacy: .public)"
            )
            return false
        }
    }

    public func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func registerCategories() {
        let categories = Set(AdminNotificationCategory.allCases.map { category in
            UNNotificationCategory(
                identifier: category.rawValue,
                actions: [],
                intentIdentifiers: [],
                options: []
            )
        })
        UNUserNotificationCenter.current().setNotificationCategories(categories)
    }

    // MARK: - Device token registration

    /// Sends the APNs token to the backend so it can address this device.
    ///
    /// Without this the entire push feature is inert — six declared categories,
    /// badge handling and routing, none of it reachable, because the token never
    /// left the device. (Audit H-5.)
    public func registerDeviceToken(_ token: String) async {
        guard AppConfiguration.isBackendConfigured else {
            Self.logger.notice("Backend not configured; device token not registered")
            return
        }

        struct Registration: Encodable {
            let deviceToken: String
            let deviceIdentifier: String
            let platform = "ios"
            let appVersion: String
        }

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

        do {
            let request = try APIRequest.json(
                path: AppConfiguration.AuthEndpoint.registerPushToken,
                method: .post,
                body: Registration(
                    deviceToken: token,
                    deviceIdentifier: DeviceIdentity.current,
                    appVersion: version
                )
            )
            try await APIService.shared.send(request)
            Self.logger.info("Device token registered with backend")
        } catch {
            Self.logger.error(
                "Device token registration failed: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    // MARK: - Local notifications

    public func triggerLocalNotification(
        title: String,
        body: String,
        category: AdminNotificationCategory,
        userInfo: [String: String] = [:]
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category.rawValue
        content.userInfo = userInfo

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        )

        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            Self.logger.error(
                "Failed to schedule notification: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    public func clearBadge() async {
        try? await UNUserNotificationCenter.current().setBadgeCount(0)
    }

    // MARK: - UNUserNotificationCenterDelegate

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let identifier = response.notification.request.content.categoryIdentifier

        // Never log `userInfo` — payloads carry customer names and IDs. The
        // audited handler printed the whole dictionary. (Audit H-6.)
        Self.logger.info("Notification opened, category: \(identifier, privacy: .public)")

        guard let category = AdminNotificationCategory(rawValue: identifier) else { return }
        await MainActor.run {
            self.pendingDestination = category.destination
        }
    }

    @MainActor
    public func consumePendingDestination() -> NotificationDestination? {
        defer { pendingDestination = nil }
        return pendingDestination
    }
}
