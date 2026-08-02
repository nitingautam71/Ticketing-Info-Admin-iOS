import XCTest

/// UI tests.
///
/// The audited suite contained exactly one test whose single assertion was three
/// conditions joined by `||` — it passed if *any* element existed, which meant it
/// could not meaningfully fail. (Audit M-15.)
///
/// ## Why the login-screen tests are gone
///
/// Five tests here drove `LoginView` — its password field, its sign-in button,
/// and C-1's "an arbitrary password must not reach the dashboard". The app no
/// longer presents that screen: the root is now a device lock followed by the
/// web admin panel, because the backend has no JSON auth API for the native path
/// to call. Those tests did not become wrong, they became untestable — they
/// asserted against a screen that is never shown, so they could only ever fail.
///
/// **C-1 is still guarded, in two places that can actually observe it:**
///
/// * `AuthTests.testLoginRejectsArbitraryPasswords` — the real guard. It asserts
///   at the service level that `AuthenticationService.login` refuses arbitrary
///   passwords, which is where the audited bypass lived. Untouched and passing.
/// * `testNativeDashboardIsNeverReachableWithoutAuthentication` below — the UI
///   half: launching the app must not surface admin content.
///
/// Do not delete either. If a native login screen returns, restore the original
/// five tests alongside it.
///
/// ## What the simulator can and cannot reach
///
/// CI simulators have no passcode enrolled, so
/// `LAContext.canEvaluatePolicy(.deviceOwnerAuthentication)` is false and
/// `AppLockManager` deliberately skips the lock rather than stranding the user
/// behind a screen with no way through. The app therefore launches straight into
/// `AdminPanelView` here, while on a real device it launches to the lock. These
/// tests are written to hold in both states rather than assuming either.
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

    // MARK: - C-1 regression, UI level

    /// The audited build let the password "1234" through to a fully populated
    /// dashboard with no server involved. There is no longer a native login
    /// screen to type into, so the equivalent assertion is that the native
    /// dashboard is not reachable at all on launch — authentication now happens
    /// server-side, inside the panel.
    func testNativeDashboardIsNeverReachableWithoutAuthentication() {
        XCTAssertFalse(
            app.navigationBars["Admin Dashboard"].waitForExistence(timeout: 8),
            """
            The native dashboard appeared without authentication. \
            Audit finding C-1 has regressed.
            """
        )
    }

    /// The app must settle into one of its two known root states rather than a
    /// blank window — which is what a crash on launch, or a routing change that
    /// leaves nothing presented, would produce.
    func testAppLaunchesIntoAKnownRootState() {
        XCTAssertTrue(
            waitForRootState(timeout: 30),
            "The app presented neither the lock screen nor the admin panel."
        )
    }

    // MARK: - Helpers

    /// Waits for either root state.
    ///
    /// Which one appears depends on whether the device can evaluate owner
    /// authentication — a real phone locks, a CI simulator with no passcode goes
    /// straight to the panel — so both are polled rather than waited on in turn.
    /// Waiting on the wrong one first would spend the entire timeout before ever
    /// checking the other.
    ///
    /// Matches on accessibility *identifiers*. The unlock button's label
    /// interpolates the enrolled biometry ("Face ID", "Touch ID", or
    /// "Biometrics" when nothing is enrolled), so matching on the label made the
    /// result depend on the hardware the test happened to run against.
    @discardableResult
    private func waitForRootState(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if app.buttons["adminPanel.signOut"].exists || app.buttons["appLock.unlock"].exists {
                return true
            }
            // waitForExistence doubles as the poll interval; it returns as soon
            // as the element appears rather than sleeping the full second.
            _ = app.buttons["adminPanel.signOut"].waitForExistence(timeout: 1)
        }
        return false
    }

    // MARK: - Accessibility

    /// Guards the §9 finding that no accessibility labels existed anywhere.
    ///
    /// Scoped to the app's own chrome. The previous version asserted that *no*
    /// button anywhere lacked a label, which cannot hold once a `WKWebView` is on
    /// screen — the buttons inside a loaded web page are the remote site's, not
    /// this app's, and their labels are not ours to guarantee.
    func testAppChromeExposesAccessibilityLabels() {
        XCTAssertTrue(
            waitForRootState(timeout: 30),
            "Neither the admin panel nor the lock screen appeared."
        )

        let signOut = app.buttons["adminPanel.signOut"]
        let reload = app.buttons["adminPanel.reload"]
        let unlock = app.buttons["appLock.unlock"]

        // Elements are located by identifier; it is the *label* being asserted
        // on, since that is what VoiceOver actually announces.
        if signOut.exists {
            XCTAssertFalse(signOut.label.isEmpty, "Sign out exposes no accessibility label.")
            XCTAssertTrue(reload.exists, "The reload control is missing from the panel.")
            XCTAssertFalse(reload.label.isEmpty, "Reload exposes no accessibility label.")
        } else {
            XCTAssertTrue(unlock.exists)
            XCTAssertFalse(unlock.label.isEmpty, "Unlock exposes no accessibility label.")
        }
    }
}
