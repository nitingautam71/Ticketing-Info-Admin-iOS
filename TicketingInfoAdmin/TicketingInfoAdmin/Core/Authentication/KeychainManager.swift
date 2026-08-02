import Foundation
import LocalAuthentication
import Security

/// Keychain wrapper.
///
/// Two changes from the audited version, both security-relevant:
///
/// 1. **Biometric access control.** `saveBiometricProtected` attaches a
///    `SecAccessControl` requiring `.biometryCurrentSet`. The Secure Enclave then
///    refuses to release the data without a live biometric match. Previously the
///    app called `LAContext.evaluatePolicy`, and on `true` read an unprotected
///    Keychain item — a check decoupled from the secret, enforced in application
///    code, and therefore defeated by a patched binary or a hooked
///    `evaluatePolicy`. (Audit C-3.)
///
/// 2. **Tighter accessibility class.** `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`
///    replaces `...AfterFirstUnlockThisDeviceOnly`, which left Super Admin
///    credentials readable while the device was locked. (Audit C-2.)
///
/// `.biometryCurrentSet` rather than `.biometryAny` is deliberate: enrolling a
/// new face or fingerprint invalidates the item, so an attacker who compels a
/// passcode and adds their own biometric still cannot reach the token.
public final class KeychainManager {

    public static let shared = KeychainManager()

    private let serviceName = "org.ticketing-info.admin.keychain"

    private init() {}

    public enum KeychainError: LocalizedError {
        case itemNotFound
        case unexpectedStatus(OSStatus)
        case dataConversionError
        case accessControlCreationFailed(String)
        case biometryUnavailable
        case userCancelled

        public var errorDescription: String? {
            switch self {
            case .itemNotFound:
                return "The requested item was not found in the Keychain."
            case .unexpectedStatus(let status):
                let message = SecCopyErrorMessageString(status, nil) as String? ?? "unknown"
                return "Keychain operation failed (\(status)): \(message)"
            case .dataConversionError:
                return "Could not convert Keychain data."
            case .accessControlCreationFailed(let detail):
                return "Could not create Keychain access control: \(detail)"
            case .biometryUnavailable:
                return "Biometric authentication is not available or not enrolled."
            case .userCancelled:
                return "Authentication was cancelled."
            }
        }
    }

    // MARK: - Standard (non-biometric) storage

    /// For values that are not credentials — user profile, preferences.
    /// Credentials belong in `saveBiometricProtected`.
    public func save(key: String, data: Data) throws {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key
        ]

        SecItemDelete(query as CFDictionary)

        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    public func saveString(key: String, value: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.dataConversionError
        }
        try save(key: key, data: data)
    }

    public func read(key: String) throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            // Suppress any authentication UI on this path. A non-interactive read
            // of an item that turns out to be biometry-protected should fail fast
            // rather than surprise the user with a Face ID prompt.
            kSecUseAuthenticationUI as String: kSecUseAuthenticationUIFail
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status != errSecItemNotFound else { throw KeychainError.itemNotFound }
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
        guard let data = result as? Data else { throw KeychainError.dataConversionError }

        return data
    }

    public func readString(key: String) -> String? {
        guard let data = try? read(key: key) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Biometry-protected storage

    /// Stores `data` such that the OS will only release it after a successful
    /// biometric match against the currently enrolled set.
    public func saveBiometricProtected(key: String, data: Data) throws {
        var accessControlError: Unmanaged<CFError>?
        guard let accessControl = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            .biometryCurrentSet,
            &accessControlError
        ) else {
            let detail = (accessControlError?.takeRetainedValue() as Error?)?
                .localizedDescription ?? "unknown"
            throw KeychainError.accessControlCreationFailed(detail)
        }

        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessControl as String: accessControl
        ]

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    public func saveBiometricProtectedString(key: String, value: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.dataConversionError
        }
        try saveBiometricProtected(key: key, data: data)
    }

    /// Reads a biometry-protected item. The system presents the biometric prompt;
    /// this call suspends until the user responds.
    ///
    /// The `reason` is what the user sees in the system sheet, so it should say
    /// what is about to happen, not merely "authenticate".
    public func readBiometricProtected(key: String, reason: String) async throws -> Data {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        // Force a fresh evaluation every time. Without this, a match made minutes
        // ago could silently satisfy a later read.
        context.touchIDAuthenticationAllowableReuseDuration = 0

        var evaluationError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                        error: &evaluationError) else {
            throw KeychainError.biometryUnavailable
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationContext as String: context,
            kSecUseOperationPrompt as String: reason
        ]

        return try await withCheckedThrowingContinuation { continuation in
            // SecItemCopyMatching blocks while the biometric sheet is up, so it
            // must not run on the main thread.
            DispatchQueue.global(qos: .userInitiated).async {
                var result: AnyObject?
                let status = SecItemCopyMatching(query as CFDictionary, &result)

                switch status {
                case errSecSuccess:
                    if let data = result as? Data {
                        continuation.resume(returning: data)
                    } else {
                        continuation.resume(throwing: KeychainError.dataConversionError)
                    }
                case errSecItemNotFound:
                    continuation.resume(throwing: KeychainError.itemNotFound)
                case errSecUserCanceled, errSecAuthFailed:
                    continuation.resume(throwing: KeychainError.userCancelled)
                default:
                    continuation.resume(throwing: KeychainError.unexpectedStatus(status))
                }
            }
        }
    }

    public func readBiometricProtectedString(key: String, reason: String) async throws -> String {
        let data = try await readBiometricProtected(key: key, reason: reason)
        guard let value = String(data: data, encoding: .utf8) else {
            throw KeychainError.dataConversionError
        }
        return value
    }

    // MARK: - Deletion

    @discardableResult
    public func delete(key: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    /// Removes every item this app owns. Used on logout and on detection of a
    /// tampered session.
    @discardableResult
    public func clearAll() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
