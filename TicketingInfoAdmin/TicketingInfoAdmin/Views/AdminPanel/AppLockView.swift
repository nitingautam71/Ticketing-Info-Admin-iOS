import LocalAuthentication
import os
import SwiftUI

/// Device-local lock screen in front of the admin panel.
///
/// - Important: This is a **convenience lock, not an authorization boundary**,
///   and the distinction matters given how firmly the rest of this codebase
///   treats that line.
///
///   `KeychainManager.readBiometricProtected` is an authorization gate: the
///   Secure Enclave withholds the bytes, so forcing the return value gains
///   nothing. This is the other thing — an `LAContext.evaluatePolicy` check whose
///   `true` merely reveals a view. A patched binary bypasses it, and the
///   `admin_session` cookie sits in the WebKit container either way.
///
///   That is acceptable *here* only because it guards nothing that the cookie
///   does not already expose. It exists so a briefly unattended, unlocked phone
///   does not show the admin console. Do not reuse this pattern to protect a
///   secret, and do not describe it to anyone as securing the session.
@MainActor
final class AppLockManager: ObservableObject {

    @Published private(set) var isUnlocked = false
    @Published private(set) var failureMessage: String?
    @Published private(set) var isEvaluating = false

    private let biometrics = BiometricAuthManager.shared

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "org.ticketing-info.admin",
        category: "AppLock"
    )

    var biometricType: BiometricAuthManager.BiometricType {
        biometrics.biometricType
    }

    /// True when the device can evaluate *any* owner authentication — biometry
    /// or passcode. When it cannot, there is nothing to lock with and the lock
    /// is skipped rather than stranding the operator behind a screen with no way
    /// through.
    var canLock: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func unlockIfPossible() async {
        guard !isUnlocked, !isEvaluating else { return }

        guard canLock else {
            // No passcode and no biometry enrolled. Locking would be a dead end.
            Self.logger.info("Device has no owner authentication; skipping app lock")
            isUnlocked = true
            return
        }

        isEvaluating = true
        defer { isEvaluating = false }

        // `.deviceOwnerAuthentication`, not `...WithBiometrics`: it falls back to
        // the passcode, so a failed Face ID match or biometric lockout does not
        // make the app unusable.
        let context = LAContext()
        context.localizedFallbackTitle = "Use Passcode"

        do {
            let ok = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock the Ticketing-Info admin panel"
            )
            isUnlocked = ok
            failureMessage = ok ? nil : "Authentication was not successful."
        } catch let error as LAError where error.code == .userCancel {
            failureMessage = nil
        } catch {
            Self.logger.error("App unlock failed: \(error.localizedDescription, privacy: .public)")
            failureMessage = "Authentication was not successful."
        }
    }

    /// Re-locks when the app leaves the foreground.
    func lock() {
        guard canLock else { return }
        isUnlocked = false
        failureMessage = nil
    }
}

struct AppLockView: View {

    @ObservedObject var lock: AppLockManager

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.05, blue: 0.10)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Image(systemName: lock.biometricType.symbolName)
                    .font(.system(size: 56))
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)

                VStack(spacing: 8) {
                    Text("Ticketing-Info Admin")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)

                    Text("Locked")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                }

                if let message = lock.failureMessage {
                    Text(message)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 32)
                }

                Button {
                    Task { await lock.unlockIfPossible() }
                } label: {
                    Text(lock.isEvaluating ? "Unlocking…" : "Unlock")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(lock.isEvaluating)
                .padding(.horizontal, 48)
                .accessibilityLabel("Unlock with \(lock.biometricType.displayName) or passcode")
                // The label interpolates the enrolled biometry, so it reads
                // "Face ID" on a real phone but "Biometrics" on a simulator with
                // nothing enrolled. UI tests match on this identifier instead —
                // matching on the label made them depend on the hardware they
                // happened to run against.
                .accessibilityIdentifier("appLock.unlock")
            }
        }
        .task {
            // Prompt immediately, so the usual path is a glance rather than a tap.
            await lock.unlockIfPossible()
        }
    }
}
