import Foundation
import LocalAuthentication

/// Reports biometric capability and enrolment state.
///
/// - Important: This type answers "what biometry does this device have?" It must
///   **not** be used as an authorization gate. The audited code called
///   `authenticate(reason:)` and, on `true`, read an unprotected credential — a
///   pattern defeated by any runtime that forces the return value. Enforcement
///   now lives in `KeychainManager.readBiometricProtected`, where the Secure
///   Enclave decides. (Audit C-3.)
public final class BiometricAuthManager {

    public static let shared = BiometricAuthManager()

    private init() {}

    public enum BiometricType: Equatable {
        case none
        case touchID
        case faceID
        case opticID

        /// User-facing name, for buttons and prompts.
        public var displayName: String {
            switch self {
            case .none: return "Biometrics"
            case .touchID: return "Touch ID"
            case .faceID: return "Face ID"
            case .opticID: return "Optic ID"
            }
        }

        /// SF Symbol matching the enrolled biometry.
        public var symbolName: String {
            switch self {
            case .none: return "lock.fill"
            case .touchID: return "touchid"
            case .faceID: return "faceid"
            case .opticID: return "opticid"
            }
        }
    }

    /// Why biometry is unavailable, so the UI can say something specific rather
    /// than silently hiding the button.
    public enum Availability: Equatable {
        case available(BiometricType)
        case notEnrolled
        case lockedOut
        case unavailable

        public var biometricType: BiometricType {
            if case .available(let type) = self { return type }
            return .none
        }

        public var message: String? {
            switch self {
            case .available:
                return nil
            case .notEnrolled:
                return "No biometrics are enrolled on this device. Set up Face ID or Touch ID in Settings to use quick unlock."
            case .lockedOut:
                return "Biometric authentication is locked. Unlock your device with your passcode first."
            case .unavailable:
                return "Biometric authentication is not available on this device."
            }
        }
    }

    public var availability: Availability {
        let context = LAContext()
        var error: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                        error: &error) else {
            guard let code = error.map({ LAError.Code(rawValue: $0.code) }) ?? nil else {
                return .unavailable
            }
            switch code {
            case .biometryNotEnrolled: return .notEnrolled
            case .biometryLockout: return .lockedOut
            default: return .unavailable
            }
        }

        switch context.biometryType {
        case .touchID: return .available(.touchID)
        case .faceID: return .available(.faceID)
        case .opticID: return .available(.opticID)
        default: return .unavailable
        }
    }

    public var biometricType: BiometricType {
        availability.biometricType
    }

    public var isAvailable: Bool {
        if case .available = availability { return true }
        return false
    }
}
