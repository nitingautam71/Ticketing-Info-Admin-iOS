import Foundation
import LocalAuthentication

public final class BiometricAuthManager {
    public static let shared = BiometricAuthManager()
    
    private init() {}
    
    public enum BiometricType {
        case none
        case touchID
        case faceID
    }
    
    public var biometricType: BiometricType {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return .none
        }
        
        switch context.biometryType {
        case .touchID: return .touchID
        case .faceID: return .faceID
        default: return .none
        }
    }
    
    public func authenticate(reason: String = "Authenticate to access Ticketing-Info Admin Desk") async throws -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Use Password"
        
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            if let err = error {
                throw err
            }
            return false
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, authError in
                if let err = authError {
                    continuation.resume(throwing: err)
                } else {
                    continuation.resume(returning: success)
                }
            }
        }
    }
}
