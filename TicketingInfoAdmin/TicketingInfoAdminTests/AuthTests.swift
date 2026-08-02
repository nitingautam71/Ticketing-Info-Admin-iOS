import XCTest
@testable import TicketingInfoAdmin

/// Authentication tests.
///
/// The audited suite contained one auth test which called
/// `AuthenticationService.shared.login(password: "admin")`, asserted the returned
/// email, then logged out — mutating the real singleton and the real Keychain,
/// leaving global state changed for whatever ran next. It asserted that the fake
/// login returned the fake user, so it would have passed no matter how broken the
/// authentication was. (Audit M-15.)
///
/// The most important test here is `testLoginRejectsArbitraryPasswords`, which is
/// a direct regression guard on audit finding C-1.
@MainActor
final class AuthenticationTests: XCTestCase {

    private var service: AuthenticationService!

    override func setUp() async throws {
        try await super.setUp()
        // A fresh instance per test rather than the shared singleton.
        service = AuthenticationService()
    }

    override func tearDown() async throws {
        await service?.logout()
        service = nil
        try await super.tearDown()
    }

    // MARK: - C-1 regression

    /// The audited implementation accepted any password of four or more
    /// characters and granted `.superAdmin`. If this test ever fails, that
    /// vulnerability has been reintroduced.
    func testLoginRejectsArbitraryPasswords() async {
        let attempts = ["1234", "aaaa", "admin", "admin123", "password", "0000", "        "]

        for attempt in attempts {
            do {
                _ = try await service.login(password: attempt)
                XCTFail("Password '\(attempt)' was accepted. Audit finding C-1 has regressed.")
            } catch {
                // Expected. Either backendNotConfigured or invalidCredentials.
                XCTAssertFalse(
                    service.isAuthenticated,
                    "Failed login for '\(attempt)' must not leave the user authenticated."
                )
            }
        }
    }

    func testEmptyPasswordIsRejected() async {
        do {
            _ = try await service.login(password: "")
            XCTFail("Empty password was accepted.")
        } catch {
            XCTAssertFalse(service.isAuthenticated)
        }
    }

    func testLoginFailsClosedWithoutBackend() async throws {
        try XCTSkipIf(
            AppConfiguration.isBackendConfigured,
            "Backend is configured; this test covers the unconfigured case."
        )

        do {
            _ = try await service.login(password: "any-plausible-password")
            XCTFail("Login succeeded with no backend configured.")
        } catch let error as AuthenticationError {
            #if DEBUG
            // In DEBUG the developer-only path rejects anything but its sentinel.
            XCTAssertEqual(error, .invalidCredentials)
            #else
            XCTAssertEqual(error, .backendNotConfigured)
            #endif
        }
    }

    // MARK: - Session state

    func testStartsUnauthenticated() {
        XCTAssertFalse(service.isAuthenticated)
        XCTAssertNil(service.currentUser)
    }

    func testLogoutClearsAllState() async {
        await service.logout()

        XCTAssertFalse(service.isAuthenticated)
        XCTAssertNil(service.currentUser)
        XCTAssertFalse(service.hasStoredSession)
    }

    /// C-2 regression: the audited build persisted the operator's plaintext
    /// password under this key so it could silently re-login.
    func testNoPlaintextPasswordIsEverStored() async throws {
        _ = try? await service.login(password: "some-password-value")

        let stored = KeychainManager.shared.readString(key: "admin_saved_password")
        XCTAssertNil(stored, "A plaintext password was found in the Keychain. Audit finding C-2 has regressed.")
    }

    /// Legacy items from the pre-audit build must be purged on init.
    func testLegacyCredentialsArePurgedOnLaunch() throws {
        try KeychainManager.shared.saveString(key: "admin_saved_password", value: "leaked")
        try KeychainManager.shared.saveString(key: "admin_auth_token", value: "ti_adm_sec_token_stale")

        _ = AuthenticationService()

        XCTAssertNil(KeychainManager.shared.readString(key: "admin_saved_password"))
        XCTAssertNil(KeychainManager.shared.readString(key: "admin_auth_token"))
    }

    // MARK: - Session expiry

    func testExpiredSessionIsRecognised() {
        let expired = AuthSession(
            accessToken: "a",
            refreshToken: "r",
            expiresAt: Date().addingTimeInterval(-60),
            user: makeUser()
        )
        XCTAssertTrue(expired.isExpired)
        XCTAssertTrue(expired.needsRefresh)
    }

    func testSessionNearingExpiryRequestsRefresh() {
        let nearlyExpired = AuthSession(
            accessToken: "a",
            refreshToken: "r",
            expiresAt: Date().addingTimeInterval(AppConfiguration.tokenRefreshLeeway - 10),
            user: makeUser()
        )
        XCTAssertFalse(nearlyExpired.isExpired)
        XCTAssertTrue(nearlyExpired.needsRefresh, "Should refresh before expiry, not after.")
    }

    func testFreshSessionDoesNotRequestRefresh() {
        let fresh = AuthSession(
            accessToken: "a",
            refreshToken: "r",
            expiresAt: Date().addingTimeInterval(3600),
            user: makeUser()
        )
        XCTAssertFalse(fresh.isExpired)
        XCTAssertFalse(fresh.needsRefresh)
    }

    private func makeUser() -> AdminUser {
        AdminUser(email: "t@example.com", name: "Test", role: .analyst, isTwoFactorEnabled: false)
    }
}

// MARK: - Keychain

final class KeychainTests: XCTestCase {

    private var testKeys: [String] = []

    override func tearDown() {
        testKeys.forEach { KeychainManager.shared.delete(key: $0) }
        testKeys.removeAll()
        super.tearDown()
    }

    private func makeKey(_ label: String) -> String {
        let key = "test_\(label)_\(UUID().uuidString)"
        testKeys.append(key)
        return key
    }

    func testRoundTripString() throws {
        let key = makeKey("roundtrip")
        try KeychainManager.shared.saveString(key: key, value: "value-123")
        XCTAssertEqual(KeychainManager.shared.readString(key: key), "value-123")
    }

    func testOverwriteReplacesValue() throws {
        let key = makeKey("overwrite")
        try KeychainManager.shared.saveString(key: key, value: "first")
        try KeychainManager.shared.saveString(key: key, value: "second")
        XCTAssertEqual(KeychainManager.shared.readString(key: key), "second")
    }

    func testReadingMissingKeyThrowsItemNotFound() {
        XCTAssertThrowsError(try KeychainManager.shared.read(key: "definitely_absent_\(UUID())")) { error in
            guard case KeychainManager.KeychainError.itemNotFound = error else {
                return XCTFail("Expected itemNotFound, got \(error)")
            }
        }
    }

    func testDeleteRemovesValue() throws {
        let key = makeKey("delete")
        try KeychainManager.shared.saveString(key: key, value: "temp")
        XCTAssertTrue(KeychainManager.shared.delete(key: key))
        XCTAssertNil(KeychainManager.shared.readString(key: key))
    }

    /// Deleting something absent is a no-op, not a failure.
    func testDeletingAbsentKeySucceeds() {
        XCTAssertTrue(KeychainManager.shared.delete(key: "absent_\(UUID())"))
    }

    func testBinaryDataRoundTrip() throws {
        let key = makeKey("binary")
        let data = Data((0..<256).map { UInt8($0 % 256) })
        try KeychainManager.shared.save(key: key, data: data)
        XCTAssertEqual(try KeychainManager.shared.read(key: key), data)
    }
}
