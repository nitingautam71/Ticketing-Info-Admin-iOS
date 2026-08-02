import XCTest
@testable import TicketingInfoAdmin

final class AuthTests: XCTestCase {
    
    func testKeychainSaveAndRead() throws {
        let testKey = "test_key_\(UUID().uuidString)"
        let testValue = "secret_admin_token_123"
        
        try KeychainManager.shared.saveString(key: testKey, value: testValue)
        let readVal = KeychainManager.shared.readString(key: testKey)
        
        XCTAssertEqual(readVal, testValue)
        KeychainManager.shared.delete(key: testKey)
    }
    
    func testAuthenticationServiceLogin() async throws {
        let authService = AuthenticationService.shared
        let user = try await authService.login(password: "admin", rememberMe: true)
        
        XCTAssertEqual(user.email, "admin@ticketing-info.org")
        XCTAssertTrue(authService.isAuthenticated)
        
        authService.logout()
        XCTAssertFalse(authService.isAuthenticated)
        XCTAssertNil(authService.currentUser)
    }
}
