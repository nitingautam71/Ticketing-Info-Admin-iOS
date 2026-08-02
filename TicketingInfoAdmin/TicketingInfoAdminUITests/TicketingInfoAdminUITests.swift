import XCTest

/// UI tests.
///
/// The audited suite contained exactly one test whose single assertion was three
/// conditions joined by `||` — it passed if *any* element existed, which meant it
/// could not meaningfully fail. (Audit M-15.)
final class TicketingInfoAdminUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Login screen

    func testLoginScreenPresentsRequiredControls() {
        let passwordField = app.secureTextFields["Admin password"]
        XCTAssertTrue(
            passwordField.waitForExistence(timeout: 10),
            "The password field must be present and accessibility-labelled."
        )

        XCTAssertTrue(
            app.buttons["Sign in to dashboard"].exists,
            "The sign-in button must be present and accessibility-labelled."
        )
    }

    func testSignInIsDisabledUntilPasswordEntered() {
        let signIn = app.buttons["Sign in to dashboard"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        XCTAssertFalse(signIn.isEnabled, "Sign in should be disabled with an empty password.")

        let field = app.secureTextFields["Admin password"]
        field.tap()
        field.typeText("something")

        XCTAssertTrue(signIn.isEnabled, "Sign in should enable once a password is entered.")
    }

    /// C-1 regression at the UI level. Typing an arbitrary password must not
    /// reach the dashboard. In the audited build, "1234" did.
    func testArbitraryPasswordDoesNotReachDashboard() {
        let field = app.secureTextFields["Admin password"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        field.tap()
        field.typeText("1234")
        app.buttons["Sign in to dashboard"].tap()

        // Give any navigation a chance to occur before asserting it did not.
        let dashboard = app.navigationBars["Admin Dashboard"]
        XCTAssertFalse(
            dashboard.waitForExistence(timeout: 5),
            "Password '1234' reached the dashboard. Audit finding C-1 has regressed."
        )

        XCTAssertTrue(
            app.secureTextFields["Admin password"].exists,
            "Should remain on the login screen after a rejected password."
        )
    }

    /// The audited login cleared the password field before checking the outcome,
    /// so a failed attempt wiped the user's input.
    func testPasswordIsPreservedAfterFailedAttempt() {
        let field = app.secureTextFields["Admin password"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        field.tap()
        field.typeText("wrong-password")
        app.buttons["Sign in to dashboard"].tap()

        XCTAssertTrue(app.buttons["Sign in to dashboard"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.buttons["Sign in to dashboard"].isEnabled,
            "The field should still contain text, leaving the button enabled."
        )
    }

    // MARK: - Accessibility

    /// Guards the §9 finding that no accessibility labels existed anywhere.
    func testKeyControlsExposeAccessibilityLabels() {
        XCTAssertTrue(app.secureTextFields["Admin password"].waitForExistence(timeout: 10))

        let unlabelled = app.buttons.allElementsBoundByIndex.filter {
            $0.exists && ($0.label.isEmpty)
        }
        XCTAssertTrue(
            unlabelled.isEmpty,
            "Found \(unlabelled.count) button(s) with no accessibility label."
        )
    }
}
