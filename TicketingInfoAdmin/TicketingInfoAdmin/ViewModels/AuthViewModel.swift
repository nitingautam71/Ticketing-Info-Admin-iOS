import Combine
import Foundation
import SwiftUI

@MainActor
public final class AuthViewModel: ObservableObject {

    @Published public var passwordInput = ""
    @Published public private(set) var isLoading = false
    @Published public private(set) var errorMessage: String?

    @Published public private(set) var biometricAvailability: BiometricAuthManager.Availability = .unavailable
    @Published public private(set) var hasStoredSession = false

    private let authService: AuthenticationService
    private let biometrics: BiometricAuthManager

    public init(
        authService: AuthenticationService = .shared,
        biometrics: BiometricAuthManager = .shared
    ) {
        self.authService = authService
        self.biometrics = biometrics
        refreshBiometricState()
    }

    public func refreshBiometricState() {
        biometricAvailability = biometrics.availability
        hasStoredSession = authService.hasStoredSession
    }

    /// Only offered when biometry is usable *and* there is something to unlock.
    /// The audited UI showed the button whenever biometry existed, so a fresh
    /// install presented "Unlock with Face ID" with no session to unlock.
    public var canOfferBiometricUnlock: Bool {
        biometrics.isAvailable && hasStoredSession
    }

    public var biometricButtonTitle: String {
        "Unlock with \(biometricAvailability.biometricType.displayName)"
    }

    public var biometricSymbolName: String {
        biometricAvailability.biometricType.symbolName
    }

    // MARK: - Actions

    public func login() async {
        let password = passwordInput
        guard !password.isEmpty else {
            errorMessage = "Please enter your admin password."
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            _ = try await authService.login(password: password)
            // Clear on success only. The audited code cleared the field before
            // checking the outcome, so a failed attempt wiped what the user typed
            // and they had to start over.
            passwordInput = ""
        } catch {
            errorMessage = error.localizedDescription
        }

        refreshBiometricState()
    }

    public func unlockWithBiometrics() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            _ = try await authService.unlockWithBiometrics()
        } catch AuthenticationError.biometricsFailed {
            // Cancelling a Face ID prompt is a normal user action, not an error
            // worth shouting about.
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }

        refreshBiometricState()
    }

    public func dismissError() {
        errorMessage = nil
    }
}
