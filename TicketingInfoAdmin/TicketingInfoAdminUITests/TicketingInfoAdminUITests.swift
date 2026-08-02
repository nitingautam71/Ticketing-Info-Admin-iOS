import XCTest

final class TicketingInfoAdminUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testLoginViewAppearance() throws {
        let app = XCUIApplication()
        app.launch()
        
        XCTAssertTrue(app.staticTexts["Ticketing-"].exists || app.secureTextFields["Enter master password"].exists || app.buttons["Sign In to Dashboard"].exists)
    }
}
