import Foundation
import Combine
import SwiftUI

@MainActor
public final class AuthViewModel: ObservableObject {
    @Published public var passwordInput: String = ""
    @Published public var rememberMe: Bool = true
    @Published public var isLoading: Bool = false
    @Published public var errorMessage: String? = nil
    @Published public var isBiometricsAvailable: Bool = false
    @Published public var biometricName: String = "Face ID"
    
    private let authService = AuthenticationService.shared
    private let biometricsManager = BiometricAuthManager.shared
    
    public init() {
        checkBiometrics()
    }
    
    public func checkBiometrics() {
        let type = biometricsManager.biometricType
        self.isBiometricsAvailable = (type != .none)
        switch type {
        case .faceID: self.biometricName = "Face ID"
        case .touchID: self.biometricName = "Touch ID"
        default: self.biometricName = "Biometrics"
        }
    }
    
    public func login() async {
        guard !passwordInput.isEmpty else {
            errorMessage = "Please enter your admin password."
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            _ = try await authService.login(password: passwordInput, rememberMe: rememberMe)
            passwordInput = ""
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    public func loginWithBiometrics() async {
        isLoading = true
        errorMessage = nil
        
        do {
            let success = try await authService.loginWithBiometrics()
            if !success {
                errorMessage = "Biometric authentication failed or cancelled."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    public func logout() {
        authService.logout()
    }
}
