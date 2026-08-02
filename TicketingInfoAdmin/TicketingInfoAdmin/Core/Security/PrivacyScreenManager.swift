import os
import SwiftUI
import UIKit

/// Covers the UI while the app is not frontmost.
///
/// When an app is backgrounded, iOS captures a snapshot for the app switcher and
/// writes it to disk. In this app that snapshot can contain customer names, email
/// addresses, phone numbers, travel budgets and visitor IP addresses. The audited
/// build had no protection. (Audit M-17.)
///
/// The overlay is installed on `willResignActive` — which fires *before* the
/// snapshot is taken, including for the app switcher and for the control centre
/// pull-down — and removed on `didBecomeActive`.
@MainActor
public final class PrivacyScreenManager {

    public static let shared = PrivacyScreenManager()

    private var overlayWindow: UIWindow?
    private var observers: [NSObjectProtocol] = []

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "org.ticketing-info.admin",
        category: "PrivacyScreen"
    )

    private init() {}

    public func start() {
        guard observers.isEmpty else { return }

        let center = NotificationCenter.default

        observers.append(
            center.addObserver(
                forName: UIApplication.willResignActiveNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { PrivacyScreenManager.shared.showOverlay() }
            }
        )

        observers.append(
            center.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { PrivacyScreenManager.shared.hideOverlay() }
            }
        )
    }

    public func stop() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        hideOverlay()
    }

    private func showOverlay() {
        guard overlayWindow == nil,
              let scene = UIApplication.shared.connectedScenes
                  .compactMap({ $0 as? UIWindowScene })
                  .first(where: { $0.activationState != .unattached })
        else { return }

        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.isUserInteractionEnabled = false
        window.rootViewController = UIHostingController(rootView: PrivacyOverlayView())
        window.rootViewController?.view.backgroundColor = .clear
        window.makeKeyAndVisible()

        overlayWindow = window
    }

    private func hideOverlay() {
        overlayWindow?.isHidden = true
        overlayWindow = nil
    }
}

/// Branded cover shown in the app switcher instead of live customer data.
struct PrivacyOverlayView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.08, blue: 0.15),
                    Color(red: 0.02, green: 0.04, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(.orange)

                Text("Ticketing-Info Admin")
                    .font(.headline)
                    .foregroundStyle(.white)

                Text("Content hidden")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ticketing-Info Admin. Content hidden for privacy.")
    }
}
