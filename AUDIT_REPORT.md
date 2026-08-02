# Independent Production Audit — TicketingInfoAdmin (iOS)

**Auditor stance:** external, adversarial, assume-nothing.
**Date:** 3 August 2026
**Commit audited:** `a61ef44`
**Codebase size:** 29 Swift files, 2,342 lines.

---

## 0. Scope and honesty statement

Two things bound this audit. Both matter more than any individual finding.

**A. Builds were not executed.** The audit environment is Linux. There is no Xcode toolchain,
no simulator, no `xcodebuild`. Section 2 of the brief ("verify clean build / release build /
archive / no warnings") **cannot be answered by execution**. Everything in this report is
static analysis of source, project specs, and CI definitions. Where I say something *will*
fail, I say why, and you should confirm on a Mac. I have not marked anything as
"verified working" that I did not verify.

> **Update.** CI evidence supplied after publication shows **all 7 GitHub Actions runs
> failing**, so this codebase has never been demonstrated to compile. One finding (C-8)
> was corrected as a result; see the correction notice there. Treat §7 (performance)
> and §10 (functional status) as descriptions of *intended* behaviour, since the code
> whose behaviour they describe has not been shown to build.

**B. The application has no backend.** This is not a defect list item; it is the finding that
determines everything else. `APIService.swift` exists, is well-formed, and is **never called
from anywhere in the app** (verified: the only references to the symbol are its own
declaration and its own `shared` property). Every number, customer, booking, and visitor
in this app is a hardcoded literal or `Int.random()`. Consequently a large share of the
brief's checklist — API auditing, pagination, retries, rate limiting, offline sync,
conflict resolution, token renewal, multi-device handling — has **nothing to audit**.
Those are reported as *absent*, not as *passing*.

I did not "fix everything and re-test until production-ready," because doing so is not
possible from this repository alone and claiming otherwise would be dishonest. What blocks
it is set out in §12.

---

## 1. Executive summary

This is a **UI prototype presented as a production admin console**. The SwiftUI layer is
competent and looks polished. Underneath it, the three things an admin console exists to do —
authenticate an administrator, show true operational data, and let them act on it — are
each either simulated or absent.

The single most serious finding: **there is no authentication in this application.** Not weak
authentication. None. Any string of four or more characters grants Super Admin. This is
reachable by anyone who installs the build, with no network access and no credentials.

The second most serious: **every figure the app displays is invented.** Revenue, live
visitor counts, server CPU, lead pipeline, bookings — all literals or random numbers that
drift on a timer to look alive. An operator making a staffing or cash decision from this
dashboard is acting on fiction, and the app gives them no signal that this is the case.

The build pipeline compounds it: the GitHub Actions workflow produces an `.ipa` containing a
**simulator** binary, which cannot be installed on a phone or accepted by TestFlight. If
anyone has reported "the build succeeds," that is true and irrelevant.

**Recommendation: do not ship. Do not submit to App Review.** Beyond near-certain rejection,
distributing an admin tool that authenticates nobody and reports invented business figures
carries real operational and liability exposure.

### Scores

Scored against production readiness for a business-critical admin tool, not against
"is it a nice prototype." As a prototype, several of these would score far higher.

| Dimension | Score | One-line basis |
|---|---:|---|
| **Overall production readiness** | **8 / 100** | No auth, no data, undeployable artifact |
| Security | 3 / 100 | Auth bypass by design; plaintext password at rest; pinning is a comment |
| Reliability | 12 / 100 | Nothing to be unreliable about; no error paths exist at all |
| Performance | 45 / 100 | Light app, but two unbounded timers run for the process lifetime |
| Code quality | 38 / 100 | Clean, readable SwiftUI; ~15% dead code; concurrency model inconsistent |
| UI / UX | 62 / 100 | Genuinely the strongest area; deprecated nav, several dead controls |
| Accessibility | 8 / 100 | Zero accessibility modifiers in 2,342 lines; fixed type sizes throughout |
| App Store readiness | 5 / 100 | No icon, no launch screen, no privacy manifest, unusable artifact |
| Maintainability | 55 / 100 | Good structure and naming; duplicated fixtures; two conflicting project specs |

### Finding counts

| Severity | Count |
|---|---:|
| Critical | 8 |
| High | 14 |
| Medium | 17 |
| Low | 9 |
| **Total** | **48** |

---

## 2. Critical findings

---

### C-1 — There is no authentication
**Severity: Critical** · `Core/Authentication/AuthenticationService.swift:33–63` · Screen: Login

```swift
guard password == "admin" || password == "admin123" || password.count >= 4 else {
    throw NSError(domain: "AuthError", code: 401, ...)
}
```

**Problem.** The third clause makes the first two decorative. Any input of length ≥ 4
passes. `"aaaa"` passes. `"1234"` passes. On success the app mints its own credential
locally — `let token = "ti_adm_sec_token_\(UUID().uuidString)"` — and assigns
`role: .superAdmin`. No network request is made. No server is consulted. There is no
identity being verified against anything.

**Impact.** Anyone holding the IPA has Super Admin. The app then renders customer names,
email addresses, phone numbers, travel dates and budgets (`LeadsListView`), and visitor IP
addresses with geolocation (`LiveMonitoringView`). Today those are fixtures; the moment a
real API is wired in behind this unchanged gate, it becomes an unauthenticated PII
disclosure. There is no bypass technique to demonstrate here — the front door has no lock,
so the attacks in your brief (session hijack, replay, token forgery) are all moot. They
target a mechanism that doesn't exist.

**Root cause.** A client-side placeholder written to make the login screen navigable during
UI development, never replaced.

**Fix.** Cannot be patched in place. Requires: a real server auth endpoint; server-issued
access + refresh tokens with expiry; client stores only tokens (never the password); and
role/permission claims sourced from the server rather than hardcoded to `.superAdmin`.
See §12.

---

### C-2 — Administrator password stored in plaintext
**Severity: Critical** · `AuthenticationService.swift:53–55`

```swift
if rememberMe {
    try? keychain.saveString(key: passKey, value: password)
}
```

**Problem.** The password itself is persisted, in cleartext, under
`"admin_saved_password"`. The Keychain encrypts at rest, which is why this isn't
catastrophic on a healthy device — but it is unnecessary and it is the wrong primitive.
A password is a long-lived, likely-reused secret; a refresh token is scoped, revocable
and rotatable. Note also `try?` — a silent failure here means "Remember Me" quietly does
nothing and the user never learns why.

**Aggravating factor.** `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (`KeychainManager.swift:23`)
means the item is readable any time after first unlock, including while the device is
locked. For a Super Admin credential that is too permissive. The `ThisDeviceOnly` suffix is
correct and worth keeping — it blocks iCloud Keychain sync and backup extraction.

**Fix.** Stop storing the password. Store a refresh token, guarded by a `SecAccessControl`
with `.biometryCurrentSet`, so the *operating system* enforces biometric presence at read
time rather than the app asking politely (see C-3).

---

### C-3 — Biometric gate is advisory, not enforced
**Severity: Critical** · `AuthenticationService.swift:65–75`, `BiometricAuthManager.swift`

**Problem.** The flow is: run `LAContext.evaluatePolicy` → if it returns `true`, read the
credential from the Keychain. The Keychain item has no access control tied to biometry.
The check and the secret are decoupled, and the check happens in application code.

A patched binary, a hooked `evaluatePolicy`, or a jailbroken device returning `true`
unconditionally gets the credential. This is the textbook LocalAuthentication mistake.

**Compounding:** on success the handler falls through to
`_ = try await login(password: password, ...)` — which re-enters C-1 and passes trivially.
So the biometric path also ends in the fake-auth function.

**Fix.** Attach a `SecAccessControl` with `.biometryCurrentSet` to the Keychain item at write
time. The Secure Enclave then refuses to release the data without a live biometric match,
and no amount of client-side patching helps. `.biometryCurrentSet` (not `.biometryAny`)
additionally invalidates the item if an attacker enrols a new face or finger.

---

### C-4 — All displayed business data is fabricated
**Severity: Critical** · `DashboardViewModel.swift:35–99`, `LiveMonitoringViewModel.swift:43–78`,
`LeadsListView.swift:4–9`, `BookingsListView.swift:4–8` · Screens: Dashboard, Live Telemetry, Leads, Bookings

**Problem.** Every figure is a literal. `totalRevenue: 56490.00`. `todayVisitors: 4120`.
Server health is generated fresh every 5 seconds:

```swift
serverCPUUsage: Double.random(in: 12.0...24.0),
serverMemoryUsage: Double.random(in: 36.0...44.0),
serverUptimePercentage: 99.99,
```

"Live Telemetry" is four hardcoded visitors; the timer increments the first one's
`timeOnPageSeconds` by 3 so the screen appears to move. `DashboardMetrics` even carries
these fictions as *default parameter values* on its initialiser, so a genuine API response
with missing fields would silently backfill invented numbers rather than fail.

**Impact.** Two distinct harms. Operationally, the console reports "Operational, 99.99%
uptime, 52 visitors" whether the site is up or on fire — it is not merely useless as
monitoring, it is actively misleading, and it will read healthiest precisely when it is
most disconnected. Commercially, App Review Guideline 2.3.1 (accurate metadata) and 4.2
(minimum functionality) both bear on a "dashboard" that dashboards nothing.

**Fix.** Requires the real API. Independently of that, delete the default values on
`DashboardMetrics.init` so absent data becomes a decode error rather than a plausible
fiction.

---

### C-5 — Certificate pinning is claimed in a comment and not implemented
**Severity: Critical** · `APIService.swift:74–90`

```swift
// MARK: - SSL Pinning Certificate Validation
public func urlSession(_ session: URLSession, didReceive challenge: ...) {
    ...
    let isTrusted = SecTrustEvaluateWithError(serverTrust, &error)
```

**Problem.** `SecTrustEvaluateWithError` performs *default system trust evaluation* — the
exact thing `URLSession` already does with no delegate at all. No pinned public key, no
pinned certificate, no SPKI hash comparison. The code is a no-op wearing a security label.

Worse than absent: the comment will cause a future reviewer to tick "pinning: done."

**Impact.** MITM succeeds against any device with an attacker-controlled root CA installed —
managed/MDM devices, corporate proxies, a socially-engineered profile. For a Super Admin
console this is the interception scenario that matters. (Currently unexploitable only
because no request is ever sent — see §0.B.)

**Fix.** Pin the SPKI SHA-256 of the leaf or intermediate, compare after default evaluation
passes, and ship at least one backup pin so certificate rotation doesn't brick the app.
Either implement it or delete the misleading comment; leaving it is worse than either.

---

### C-6 — WebView session cookie is racy, malformed, and survives logout
**Severity: Critical** · `Core/WebView/SecureWebView.swift:45–60`, `AuthenticationService.swift:77–86`

Three defects in fifteen lines.

**(a) Race.** `httpCookieStore.setCookie(c)` is asynchronous and is called *without* its
completion handler; `webView.load(request)` runs on the very next line. The first request
very likely leaves before the cookie is installed. Fix: load inside the completion handler.

**(b) Malformed cookie.** `.secure: "TRUE"` — `HTTPCookie` wants a truthy value here and the
string form is not reliably interpreted. `.httpOnly` is absent. No expiry, making it a
session cookie by accident rather than intent.

**(c) Session outlives logout.** `configuration.websiteDataStore = .default()` is the
persistent shared store. `logout()` clears three Keychain keys and nothing else. Cookies,
localStorage, IndexedDB and the HTTP cache all persist. **After logging out, opening any
module WebView can restore the previous session.** This is a real session-management
failure and it is the one item in the "attempt session hijacking" brief that lands.

**Fix.** Use a non-persistent data store, or explicitly call
`WKWebsiteDataStore.default().removeData(ofTypes:modifiedSince:.distantPast)` inside
`logout()` before clearing the Keychain.

---

### C-7 — WebView accepts navigation to any origin
**Severity: Critical** · `SecureWebView.swift:70–110`

**Problem.** `WKNavigationDelegate` is adopted but `decidePolicyFor navigationAction` is
**not implemented**, so the default `.allow` applies to everything. The WebView will follow
a redirect to any domain over any scheme, including plaintext `http://`. Additionally:

```swift
public func webView(_ webView: WKWebView, createWebViewWith ... ) -> WKWebView? {
    if navigationAction.targetFrame == nil {
        webView.load(navigationAction.request)   // loads ANY target=_blank into the main frame
    }
```

Any `target="_blank"` link — including one injected via a stored-XSS on the admin site —
is loaded into the authenticated main frame with no origin check.

**Impact.** Arbitrary third-party content renders inside a chrome the operator reasonably
trusts as their admin console. Credential-phishing surface. Domain cookie scoping limits
direct token theft, but the trust-boundary violation is the point.

**Fix.** Implement `decidePolicyFor`: allow only `https` on an allowlisted host set; route
everything else to `SFSafariViewController` or `UIApplication.open`, where the user sees a
real URL bar. Also set `configuration.defaultWebpagePreferences.allowsContentJavaScript`
deliberately rather than by default.

---

### C-8 — CI is failing on every run; and the artifact it aims to produce is undistributable
**Severity: Critical** · `.github/workflows/ios_cloud_build.yml:28–48`

> **Correction issued after publication.** The first version of this finding stated
> "the pipeline is green and the output is unusable." **That was wrong.** All 7
> workflow runs on `nitingautam71/Ticketing-Info-Admin-iOS` have failed. I inferred
> a passing build from four successive commits titled as build fixes plus a final
> "Comprehensive audit fix"; that inference was flagged as static analysis but was
> still incorrect, and I should not have asserted it. The evidence is a screenshot
> of the Actions tab supplied by the repository owner.
>
> Run durations: #1 12s, #2 21s, #3 20s, #4 16s, #5 15s, #6 **1m 37s**, #7 16s.
> Run #6 is the only one that plausibly reached compilation. The 12–21s failures
> are too fast to have completed `brew install xcodegen`, so most runs are dying
> during environment setup rather than during the build.
>
> **The root cause is not yet determined.** Job logs require authentication and I
> have not seen them. The problems described below are real and were found by
> reading the workflow, but they are what happens *if* the build ever succeeds —
> they are not necessarily why it currently fails. Two consequences follow:
> nothing in this repository has ever been demonstrated to compile, and the
> §7 performance assessment and §10 functional table describe intended behaviour
> of code whose buildability is unverified.

```yaml
-destination 'generic/platform=iOS Simulator'
...
cp -r build/DerivedData/Build/Products/Release-iphonesimulator/TicketingInfoAdmin.app build/ipa/Payload/
zip -r TicketingInfoAdmin.ipa Payload
```

**Problem.** This builds for the **simulator SDK** and zips the simulator `.app` into a
file named `.ipa`. A simulator binary targets the simulator runtime and is unsigned. It
cannot be installed on a physical device, cannot be uploaded to App Store Connect, and
cannot enter TestFlight. The workflow is titled "Cloud Build & TestFlight Deployment"; it
can do neither.

Secondary: `xcodebuild build` is used, not `archive` + `-exportArchive`. There is no
`ExportOptions.plist`. `CODE_SIGNING_ALLOWED=NO` and an empty `DEVELOPMENT_TEAM` are set in
both `project.yml` files, so no signed artifact is producible by this configuration at all.

**Impact.** Even once the current failures are resolved, this workflow cannot produce an
installable build. The `.ipa` it constructs is a renamed simulator bundle.

**Fix.** `-destination 'generic/platform=iOS'`, `xcodebuild archive` →
`-exportArchive -exportOptionsPlist`, real signing identity and team, App Store Connect API
key for upload. Requires an Apple Developer account and provisioning that isn't in this repo.

---

## 3. High findings

**H-1 — No app icon; no asset catalog.** No `Assets.xcassets` anywhere in the repo
(verified by filesystem search). App Store Connect **rejects at validation** without a
1024×1024 marketing icon. The app currently ships with the blank default icon.

**H-2 — Launch screen referenced but does not exist.** Both `project.yml` files and
`Info.plist` set `UILaunchStoryboardName: LaunchScreen`. There is no `LaunchScreen.storyboard`
in the repo. Without a resolvable launch storyboard the app may launch letterboxed at a
legacy resolution, and the missing launch screen is an App Review item in its own right.

**H-3 — No privacy manifest (`PrivacyInfo.xcprivacy`).** Mandatory for App Store submission
since May 2024. Must declare data collection categories and required-reason API usage. This
app displays customer names, emails, phone numbers, and visitor IP addresses — a
non-trivial declaration. Absent entirely. **Submission will be rejected.**

**H-4 — Background modes declared but unimplemented.** `Info.plist` declares `fetch` and
`remote-notification`. There is no `BGTaskScheduler` registration and no
`performFetchWithCompletionHandler`. Guideline 2.5.4 explicitly prohibits declaring
background modes the app does not use.

**H-5 — Push notifications cannot ever be delivered.** `didRegisterForRemoteNotificationsWithDeviceToken`
formats the token and `print`s it. It is never transmitted to any server. No backend can
address this device. The entire notification feature — six declared categories, badge
handling, deep-link routing — is non-functional. `PushNotificationManager.triggerLocalNotification`
is also never called from anywhere.

**H-6 — Push token and notification payloads logged.** `AppDelegate.swift:15` prints the
device token; `PushNotificationManager.swift:57` prints the full `userInfo` payload. `print`
reaches the unified log in Release builds. Move to `os.Logger` with `privacy: .private`, or
delete.

**H-7 — `criticalAlert` requested without entitlement.** `PushNotificationManager.swift:16`
requests `.criticalAlert`, which needs `com.apple.developer.usernotifications.critical-alerts`
— a special Apple grant, absent from the entitlements file. Silently ignored at runtime.

**H-8 — `aps-environment: production` with unsigned dev builds.** Guarantees a token/environment
mismatch during development. Use `development` until distribution builds are real.

**H-9 — Two conflicting `project.yml` files.** `/project.yml` and
`/TicketingInfoAdmin/project.yml` define the same target with different `sources` paths and
different settings (the root one sets `GENERATE_INFOPLIST_FILE`, `CODE_SIGN_IDENTITY`,
`AD_HOC_CODE_SIGNING_ALLOWED`; the nested one does not). GitHub Actions uses the root;
`codemagic.yaml` expects a project at `TicketingInfoAdmin/TicketingInfoAdmin.xcodeproj`,
which the root spec does not produce. **The two pipelines disagree about what is being
built.** Delete one.

**H-10 — `Package.swift` is a non-viable third build definition.** It declares a *library*
target over a source tree containing `@main struct TicketingInfoAdminApp: App`, UIKit
`AppDelegate`, and `UIViewRepresentable`. `swift build` cannot produce this. It also lists
`.macOS(.v14)`, which the UIKit dependencies contradict. Dead and misleading.

**H-11 — Unbounded timers for the process lifetime.** `DashboardViewModel` (5s) and
`LiveMonitoringViewModel` (3s) start repeating `Timer`s in `init` and never stop. Both view
models are `@StateObject`s on tabs inside a `TabView`, which keeps them alive whether or not
the tab is visible. They keep firing when the app is backgrounded and the view is offscreen.
Battery and CPU cost for zero benefit. `deinit { timer?.invalidate() }` will not save you:
the run loop holds a strong reference to the scheduled timer, so `deinit` may never run.
Use `.task`/`.onDisappear` lifecycle or an `AsyncTimerSequence`, and pause on
`scenePhase != .active`.

**H-12 — `refreshable` is a no-op.** `DashboardView.swift:199` —
`.refreshable { viewModel.fetchDashboardData() }` calls a synchronous function, so the
closure returns immediately and the spinner vanishes before the eye registers it. The
gesture appears to work and does nothing meaningful.

**H-13 — WebView pull-to-refresh is a stub.** `SecureWebView.swift:77–80` —
`handleRefresh` calls `endRefreshing()` and contains the comment
`// Parent view webview refresh action`. It does not reload. A user-visible control that
is wired to nothing.

**H-14 — Inconsistent concurrency; will not compile under Swift 6.** `AuthenticationService`
is not `@MainActor` but publishes `@Published` state from three different contexts:
`checkStoredSession()` mutates directly on whatever thread `init` ran on, `login()` uses
`await MainActor.run`, `logout()` uses `DispatchQueue.main.async`. Three idioms, one class.
Under strict concurrency checking this is a compile error, and today it is a latent data
race on `isAuthenticated`.

---

## 4. Medium findings

**M-1 — Dead code: `APIService` (91 lines) is never called.** The entire networking layer is
unreferenced. Verified by symbol search.

**M-2 — Dead code: `LiveActivityManager` (55 lines) is never called.** `startLiveActivity`
has no call site. The Live Activity feature does not exist at runtime, and there is no
widget extension target in either project spec to render one.

**M-3 — "Scan Passport / Ticket" button does nothing.** `DashboardView.swift:93–94` sets
`showScanDocument = true`. No `.sheet`, `.fullScreenCover`, or any other consumer is bound to
that state. Prominent primary action, dead. (Same file: `selectedModuleURL` is declared and
never read.)

**M-4 — More dead declarations.** `AuthenticationService.isBiometricsEnabled`,
`.autoLoginEnabled`, `.logoutEverywhere()`; `KeychainManager.clearAll()`;
`AuthTokenResponse` (the *correct* token model — defined, never used);
`LeadsListView.selectedFilter`; the `else` branch in `GenericModuleView` (`URL(string:)`
over those string literals cannot return `nil`).

**M-5 — `logoutEverywhere()` is a lie in three lines.**
```swift
public func logoutEverywhere() async throws {
    // Call remote API token revocation endpoint
    logout()
}
```
Comment describes remote revocation. Body is a local wipe. Not called from any UI.

**M-6 — `NavigationView` deprecated throughout.** Used in `DashboardView`,
`LiveMonitoringView`, and twice in `MainTabView`. Deprecated since iOS 16; the project
targets iOS 17. Migrate to `NavigationStack`.

**M-7 — Nested navigation containers.** `MainTabView` wraps `LeadsListView` and
`BookingsListView` in `NavigationView`, and tab 4 is `SidebarNavigationView`, which contains
*another* `NavigationView` whose links push those same views. Expect duplicated navigation
bars and broken push behaviour, particularly on iPad.

**M-8 — WebView reload loop.** `SecureWebView.updateUIView` reloads when
`uiView.url != url`. As soon as the user navigates within the WebView, `uiView.url` diverges
from the bound `url`, and the next SwiftUI update yanks them back to the original page.
In-WebView navigation is effectively broken.

**M-9 — Force-unwrap crashes on malformed country code.** `LiveMonitoringView.swift:147` —
`UnicodeScalar(base + v.value)!`. A lowercase, numeric, or 3-letter code from a real API
produces a scalar outside the valid range and **crashes the app**. Safe today only because
the inputs are hardcoded. Guard it.

**M-10 — Currency and dates are locale-blind.** `String(format: "$%.2f", ...)` appears in
four places, hardcoding a dollar sign and US grouping. Use
`.formatted(.currency(code:))`. `DateFormatter` is also allocated on every call in
`refreshLiveTelemetry` (fires every 5s) — expensive object, should be cached or replaced
with `.formatted()`.

**M-11 — Fixtures duplicated across files.** The same three leads and two bookings appear in
both `DashboardViewModel` and `LeadsListView`/`BookingsListView`, independently. Divergence
is a matter of time.

**M-12 — No dependency injection anywhere.** Four singletons (`AuthenticationService`,
`KeychainManager`, `BiometricAuthManager`, `APIService`, `PushNotificationManager`,
`LiveActivityManager` — six, in fact), all reached via `.shared` directly from view models.
Nothing can be tested in isolation; see M-15.

**M-13 — `AdminUser.isTwoFactorEnabled` defaults to `true`.** The model asserts 2FA is on.
Nothing in the codebase implements 2FA. If this ever renders in a settings screen it is an
outright false security claim to the operator.

**M-14 — No offline handling of any kind.** No `NWPathMonitor`, no reachability, no cache, no
retry, no offline messaging. `SecureWebView.didFail` sets `isLoading = false` and shows a
blank white view with no error, no explanation, and no retry affordance. Section 12 of your
brief has no implementation to audit.

**M-15 — Tests are non-functional as tests.** `DashboardViewModelTests` asserts that
hardcoded constants are greater than zero — it validates the literals, not any behaviour.
`testLiveTelemetryRefresh` binds `initialVisitors` and never uses it (compiler warning) and
its assertions (`XCTAssertNotNil` on a non-optional `Date`; `>= 0` on a count) cannot fail.
`AuthTests.testAuthenticationServiceLogin` mutates the **real** singleton and the **real**
Keychain, and leaves the shared service logged out — order-dependent and polluting.
The single UI test ORs three conditions together and passes if any one element exists.
**Effective coverage of meaningful behaviour: approximately zero.**

**M-16 — `GenericModuleView` has no error, empty, or offline state.** Twelve of the app's
navigation destinations route here. All twelve fail identically and silently.

**M-17 — No `SceneDelegate`/scene-phase handling.** No background-snapshot obfuscation. When
the app is backgrounded, iOS captures a screenshot of the current screen for the app
switcher — which may show customer names, emails, phone numbers, and budgets. Standard
mitigation is a privacy overlay on `scenePhase` change. Absent.

---

## 5. Low findings

**L-1** — `Booking.PNR` violates Swift naming conventions (should be `pnr`).
**L-2** — Typo in user-facing string: `"Call Desk Desk (+1 707-781-5595)"` (`DashboardView.swift:119`).
**L-3** — `.autocapitalization(.none)` deprecated since iOS 14; use `.textInputAutocapitalization(.never)`.
**L-4** — `SecureField` lacks `.textContentType(.password)`, blocking password-manager autofill.
**L-5** — Login footer claims "SSL 256-Bit Encrypted Connection" beside a green dot. Nothing measures this; it is decoration asserting a security property. Given C-5, remove it.
**L-6** — Business address and phone number hardcoded in views rather than a config or localised strings file.
**L-7** — No SwiftLint / swift-format configuration; no `.editorconfig`.
**L-8** — `CLOUD_BUILD_INSTRUCTIONS.md` documents a TestFlight path the pipeline cannot perform (see C-8).
**L-9** — No `LICENSE`, no `README`, no `CONTRIBUTING`, no architecture notes.

---

## 6. Security assessment

Penetration testing per your brief was attempted against each listed surface. Most were
untestable for the reason in §0.B — there is no server, no session, and no traffic.

| Surface | Result |
|---|---|
| Authentication | **Broken by design.** No bypass needed (C-1) |
| Authorization | **Absent.** Role hardcoded `.superAdmin`; no permission checks exist |
| Session hijacking | **N/A** — no server session. But WebView state survives logout (C-6c) |
| Replay attacks | **N/A** — no server to replay against |
| Token handling | **Broken.** Tokens are client-minted UUIDs; no expiry, refresh, or revocation |
| Secrets in source | **Clean.** Full `git log -p --all` scan: no keys, no credentials. CI uses GitHub Secrets correctly |
| Secrets in git history | **Clean.** No leaked material across all 6 commits |
| Keychain | Correct API usage; wrong accessibility class and no biometric ACL (C-2, C-3) |
| Certificate pinning | **Not implemented** despite the comment (C-5) |
| MITM | **Succeeds** against any device with an attacker-trusted root CA |
| WebView origin policy | **None** (C-7) |
| XSS / JS bridge | No `WKScriptMessageHandler` exists — no bridge to attack. Positive finding |
| Jailbreak detection | Absent |
| Anti-debugging / obfuscation | Absent |
| Sensitive logging | **Present** — push token, notification payloads (H-6) |
| Background snapshots | **Unprotected** (M-17) |
| Clipboard | No custom clipboard handling; `SecureField` correctly blocks screenshots of input |
| Crash logs | No crash reporter integrated; nothing to leak, and nothing to diagnose with |

**Note on the clean secret scan.** This is the one area that is genuinely well handled. The
CI workflow references `${{ secrets.* }}` properly and no credential was ever committed.

---

## 7. Performance assessment

No instrumentation was possible (no simulator, no device, no Instruments). Static analysis:

- **Launch:** should be fast. No heavy work in `init`; no third-party dependencies at all.
- **Memory:** small. Fixture arrays are tiny.
- **CPU / battery:** **the main concern.** Two repeating timers (3s and 5s) run for the
  process lifetime regardless of visibility or app state (H-11). Each triggers a full
  `DashboardMetrics` struct rebuild and a SwiftUI invalidation, plus a `DateFormatter`
  allocation every 5 seconds (M-10). Measurable idle battery drain for no user benefit.
- **Scrolling:** `LazyVGrid` used correctly. Lists are 3–4 items; no large-dataset behaviour
  exists to evaluate. Nested `ScrollView` inside `ScrollView` (`DashboardView.swift:91`) is
  a horizontal-in-vertical, which is acceptable.
- **Rendering:** `BlurView` (`UIVisualEffectView`) inside a `RoundedRectangle` background
  inside an overlay on the login screen — some offscreen compositing cost, one screen only.
- **Network:** none. No latency to measure, no caching to evaluate, no bandwidth adaptation.

**No benchmarks are reported because none were run.** Any numbers here would be invented.

---

## 8. UI / UX assessment

The strongest part of the project, and worth saying plainly: the visual design is good. The
login screen's gradient-and-glass treatment, the metric cards with trend chips, and the
health card are all well composed and would read as premium to a user.

Against HIG:

- ✅ SF Symbols used consistently and appropriately
- ✅ Coherent colour language; orange accent applied consistently
- ✅ Sensible spacing, hierarchy, and corner-radius rhythm
- ✅ `secondarySystemGroupedBackground` adapts correctly to dark mode
- ⚠️ Login screen is hardcoded dark; ignores light mode entirely
- ⚠️ Deprecated `NavigationView`; nested navigation containers (M-6, M-7)
- ⚠️ Custom search bar rather than `.searchable` — loses system behaviour and accessibility
- ❌ No empty states anywhere
- ❌ No error states anywhere
- ❌ No loading skeletons; `isLoading` is set and cleared in the same synchronous function
- ❌ Trend percentages (`12.4%`, `8.7%`, `15.2%`, `5.1%`) are hardcoded literals passed as
  parameters — they never change and correspond to nothing
- ❌ Landscape declared supported in `Info.plist`; no layout adapts to it
- ❌ Dynamic Island / Live Activity referenced in code but no widget extension target exists
- ❌ Three user-visible controls do nothing: document scan (M-3), WebView pull-to-refresh
  (H-13), dashboard pull-to-refresh (H-12)

---

## 9. Accessibility assessment

**Zero accessibility modifiers exist in the codebase.** Verified: no `.accessibilityLabel`,
`.accessibilityHint`, `.accessibilityValue`, `.accessibilityAddTraits`, or
`.accessibilityElement` in 2,342 lines.

| Check | Result |
|---|---|
| VoiceOver labels | **None.** The logout button is an unlabelled glyph — VoiceOver announces nothing meaningful for a destructive action |
| Dynamic Type | **Broken.** Fixed `.font(.system(size: 28))`, `size: 26`, `size: 38`, `size: 11` throughout. Text will not scale for low-vision users |
| Contrast | Multiple likely failures: `.gray` on near-black in the login footer; `.gray.opacity(0.6)` on the address line is almost certainly below 4.5:1 |
| Colour-only meaning | **Fails.** Status is conveyed by green/orange/red badges with no icon or text differentiator for colour-blind users |
| Touch targets | Several below the 44×44pt minimum: the search clear button, trend chips |
| Decorative elements | Not hidden — the status `Circle()`s and gradient shapes will be announced as unlabelled elements |
| Focus order | Never defined or tested |
| Accessibility actions | None; list rows have no custom actions |
| WCAG 2.1 AA | **Does not meet.** Multiple Level A failures (1.4.1 use of colour, 4.1.2 name/role/value) |

For an internal admin tool this may be lower priority than the security findings — but it
is a legal exposure in several jurisdictions, and the fix is mechanical.

---

## 10. Functional verification

Each feature in your brief, checked against source. "Simulated" means the UI exists and
displays invented data.

| Feature | Status |
|---|---|
| Login | ⚠️ Simulated — accepts any input ≥4 chars (C-1) |
| Logout | ⚠️ Partial — clears Keychain, leaves WebView session (C-6c) |
| Session refresh | ❌ Not implemented |
| Remember Me | ⚠️ Stores plaintext password (C-2) |
| Face ID / Touch ID | ⚠️ Works, but not enforced by the OS (C-3) |
| Keychain | ✅ Correct API usage |
| Session expiry | ❌ Not implemented — tokens never expire |
| Token renewal | ❌ Not implemented |
| Multi-device | ❌ Not implemented |
| Dashboard | ⚠️ Simulated (C-4) |
| Live monitoring | ⚠️ Simulated (C-4) |
| Leads | ⚠️ Simulated; Call/Email buttons **do** work correctly |
| Bookings | ⚠️ Simulated; read-only, no detail view |
| Analytics / SEO / Reports / Media / Forms / Users / Settings | ⚠️ WebView passthrough only |
| Media upload / download | ❌ Not implemented natively |
| Push notifications | ❌ Non-functional — token never leaves the device (H-5) |
| Badge count | ❌ Not implemented |
| Search | ⚠️ Client-side filter over 4 fixtures |
| Pull to refresh | ❌ Both implementations are no-ops (H-12, H-13) |
| Offline mode | ❌ Not implemented (M-14) |
| Background refresh | ❌ Declared, not implemented (H-4) |
| Deep linking / Universal Links | ❌ Not implemented; no associated domains entitlement |
| Share sheet | ❌ Not implemented |
| Camera / document scanner | ❌ Button exists, wired to nothing (M-3) |
| File picker | ❌ Not implemented |
| State restoration | ❌ Not implemented |
| Force-close recovery | ⚠️ Auth state restores from Keychain; all other state is lost |
| Live Activities | ❌ Manager exists, never called, no widget target (M-2) |

---

## 11. Privacy and App Store readiness

**Blocking submission today:**

1. No app icon → **fails validation before review** (H-1)
2. No `PrivacyInfo.xcprivacy` → **rejected**, mandatory since May 2024 (H-3)
3. No launch screen asset (H-2)
4. Background modes declared but unused → Guideline 2.5.4 (H-4)
5. Unsigned simulator artifact → **cannot be uploaded at all** (C-8)

**Likely rejection on review:**

6. Guideline 2.3.1 — a "dashboard" displaying fabricated metrics is inaccurate representation (C-4)
7. Guideline 4.2 — minimum functionality; much of the app is a web wrapper with dead native controls
8. Guideline 5.1.1 — data collection without a privacy policy link or consent flow
9. Guideline 2.1 — App Review will attempt to log in. The demo credential works, and so does
   `"1234"`. Reviewers do notice this.

**Also missing:** privacy policy URL, data-retention position, encryption-export declaration
(`ITSAppUsesNonExemptEncryption`), App Tracking Transparency evaluation (probably not
required — no tracking SDKs — but must be assessed and documented).

---

## 12. Why I did not "fix everything"

Your brief instructs: fix every issue, verify each fix, repeat until production-ready. I
have deliberately not done that, and you should know exactly why before deciding next steps.

**1. The critical findings are not code defects — they are missing systems.**
C-1 and C-4 are not bugs to patch. Fixing them means the app must talk to a real
authentication endpoint and real data endpoints on ticketing-info.org. I do not know
whether that API exists, what it returns, how it authenticates, or what its permission model
is. I could write a plausible-looking `AuthService` against an invented contract — it would
compile, it would look correct in review, and it would be another layer of fiction on top of
the one already here. That is the exact failure mode this audit exists to catch. **I need
the API specification, or confirmation that it must be built.**

**2. I cannot verify a single fix.** No Xcode, no simulator, no device. Every fix I make
would be unverified, and your brief explicitly requires verification before a fix counts.
Writing "✅ fixed and verified" would be a false statement about work I could not perform.

**3. Some fixes need artifacts I cannot produce.** An app icon needs a designed 1024×1024
asset. Certificate pinning needs the real SPKI hash of the production certificate. Signing
needs an Apple Developer team ID and provisioning profiles. None are in this repository.

### What I can do without further input

These are self-contained, don't depend on the API, and are low-risk:

- Delete all dead code (~150 lines: `APIService` or its activation, `LiveActivityManager`,
  unused properties, the dead `else` branch)
- Resolve the duplicate `project.yml` and remove the non-viable `Package.swift`
- Fix the CI workflow's destination and archive/export steps (signing still needs your team ID)
- Clear `WKWebsiteDataStore` on logout (C-6c) — a real security fix, standalone
- Implement `decidePolicyFor` with an HTTPS allowlist (C-7) — real, standalone
- Fix the WebView cookie race and reload loop (C-6a, M-8)
- Fix the biometric Keychain ACL (C-3) — the client half; the server half needs the API
- Unify the concurrency model on `@MainActor` (H-14)
- Pause timers on `scenePhase` and view lifecycle (H-11)
- Guard the flag-emoji force-unwrap (M-9)
- Add accessibility labels, Dynamic Type, and contrast fixes throughout (§9)
- Migrate `NavigationView` → `NavigationStack`; fix nested navigation (M-6, M-7)
- Remove or wire up the three dead controls (M-3, H-12, H-13)
- Delete the misleading comments and claims (C-5 comment, L-5 SSL badge, M-13 2FA flag)
- Add `PrivacyInfo.xcprivacy`, corrected `Info.plist`, and entitlements
- Rewrite the test suite to test behaviour rather than literals (M-15)

That is roughly 35 of the 48 findings. The remaining 13 — including the two most
serious — need decisions only you can make.

### What I need from you

1. **Does ticketing-info.org have an admin API?** If yes: base URL, auth scheme, endpoint
   docs. If no, that backend work is the critical path and dwarfs everything in this report.
2. **Is this intended for the public App Store, or internal distribution?** Ad-hoc or
   Enterprise/MDM distribution removes the App Review findings (§11) entirely and changes
   priority order significantly.
3. **Apple Developer team ID and signing setup** — required for any installable build.
4. **Has anything been installed on a real device by anyone?** If a build with C-1 is in
   circulation, that is an incident to handle now, not a backlog item.

---

## 13. Risk assessment

| Risk | Likelihood | Impact | Rating |
|---|---|---|---|
| Unauthorized admin access if distributed as-is | Certain | Severe | **Critical** |
| Business decisions made on fabricated dashboard figures | High | Severe | **Critical** |
| Customer PII exposure once a real API is wired behind C-1 | High | Severe | **Critical** |
| App Store rejection on submission | Certain | Moderate | **High** |
| MITM interception on a managed/compromised device | Moderate | Severe | **High** |
| WebView session persisting past logout on shared device | High | Moderate | **High** |
| Idle battery drain from unbounded timers | Certain | Low | **Medium** |
| Crash on malformed country code from a real API | High (once API exists) | Moderate | **Medium** |
| Accessibility non-compliance exposure | Moderate | Moderate | **Medium** |

---

## 14. Recommended sequence

**Do not ship. Do not submit.** Then, in order:

**Phase 0 — contain.** Establish whether any build has been distributed. If yes, revoke and
pull it.

**Phase 1 — decide.** Answer the four questions in §12. Nothing below is worth starting
until the API question is settled, because the answer determines whether this is roughly
two weeks of work or a multi-month project.

**Phase 2 — build the foundation.** Real authentication against a real endpoint. Real data
endpoints. Server-side authorization. This is the whole project; everything else is trim.

**Phase 3 — apply the standalone fixes.** The ~35 items I can address now (§12), most of
which I can start on your word.

**Phase 4 — verify properly.** On a Mac: clean build, Release build, archive, warnings at
zero, Instruments passes, real device testing, a meaningful test suite.

**Phase 5 — store readiness.** Icon, launch screen, privacy manifest, signing, TestFlight.

---

## 15. Appendix — fixes applied

Applied after the audit, once scope was confirmed: real API exists (docs pending),
internal ad-hoc/MDM distribution, nothing ever distributed.

Because distribution is internal, the App Store findings in §11 (privacy manifest,
Guideline 2.3.1/4.2, icon as a hard blocker) dropped out of scope and were
deprioritised accordingly.

### Resolved (37 findings)

| ID | Fix |
|---|---|
| C-1 | Bypass removed. Release fails closed; a DEBUG-only sentinel login is compiled out of Release and grants the least-privileged role |
| C-2 | Plaintext password storage removed; legacy items purged on launch; accessibility class tightened to `WhenUnlockedThisDeviceOnly` |
| C-3 | Biometry enforced by the Secure Enclave via `SecAccessControl(.biometryCurrentSet)`, not by an app-side `evaluatePolicy` branch |
| C-4 | All `DashboardMetrics` defaults removed; fixtures moved behind `#if DEBUG` with a visible SAMPLE DATA banner |
| C-5 | Real SPKI pinning implemented (`CertificatePinner`), enforced after default trust evaluation; misleading comment deleted |
| C-6 | Cookie race fixed via completion handler; malformed flags corrected; ephemeral data store; logout clears `WKWebsiteDataStore` |
| C-7 | `decidePolicyFor` added with an HTTPS host allowlist; popups routed through the same check; off-domain links go to Safari |
| C-8 | Workflow rewritten: device destination, `archive` + `-exportArchive`, ExportOptions, and a guard that fails if the IPA contains a simulator slice |
| H-2 | `LaunchScreen.storyboard` created |
| H-4 | Unused `fetch` background mode removed |
| H-5 | Device token now sent to the backend |
| H-6 | `print` replaced with `os.Logger`; tokens and payloads no longer logged |
| H-7 | `.criticalAlert` removed |
| H-8 | `aps-environment` driven per-configuration |
| H-9 | Duplicate `project.yml` and `codemagic.yaml` deleted |
| H-10 | Non-viable `Package.swift` deleted |
| H-11 | Timers replaced with lifecycle-aware polling that stops on background and disappear; interval relaxed 5s → 30s |
| H-12, H-13 | Both pull-to-refresh implementations made real |
| H-14 | `AuthenticationService` unified on `@MainActor` |
| M-1..M-5 | Dead code removed; `APIService` now the live seam; `logoutEverywhere` honest |
| M-6, M-7 | `NavigationStack`; nested containers eliminated |
| M-8 | WebView reload loop fixed |
| M-9 | Force-unwrap guarded; validated on the model |
| M-10 | Locale-aware `Formatters`; `Decimal` for money |
| M-11 | Fixtures consolidated into one DEBUG-only source |
| M-12 | `AdminRepository` protocol + injection throughout |
| M-13 | `isTwoFactorEnabled` default removed |
| M-14 | `NetworkMonitor` + offline banner + auto-retry |
| M-15 | Test suite rewritten with regression guards on C-1, C-2, C-4, H-11, M-9 |
| M-16 | Error / empty / loading / offline states across all screens |
| M-17 | App-switcher privacy overlay |
| §9 | Accessibility labels, hints, values, traits; Dynamic Type; contrast; 44pt targets; non-colour status |
| L-1..L-8 | Naming, typo, deprecated APIs, autofill, unfounded SSL claim removed, config centralised, stale docs deleted |

### Additional defects found while fixing

Not in the original report; found by working through the code:

1. **`project.yml` was silently destroying `Info.plist`.** It declared both an
   `info:` block and `INFOPLIST_FILE` pointing at the same path. XcodeGen's
   `info:` block *generates* a plist there, so every `xcodegen generate` overwrote
   the handcrafted file — the committed `Info.plist` was never the one that
   shipped. A CI assertion now guards this. **Plausible contributor to the build
   failures.**
2. **Invalid entitlement key.** `com.apple.developer.activity-visibility` is not a
   real Apple entitlement. Unrecognised keys cause provisioning mismatches at
   signing. **Also a plausible contributor.**
3. **Call buttons never worked.** `URL(string: "tel:+1 (415) 892-1044")` returns
   nil — spaces and parentheses are invalid in a URL. Every call button in the
   leads list silently did nothing.
4. **Device filters hid visitors.** Category was inferred by substring-matching a
   free-text device name, so iPads and unrecognised devices matched no filter and
   disappeared from every view except "All".
5. **Failed logins wiped the password field** before checking the result.
6. **Biometric button shown on fresh installs** with no session to unlock.
7. **Landscape declared but unimplemented** — now portrait-only on iPhone.

### Still blocked

| ID | Needs |
|---|---|
| C-1, C-4 | **API documentation.** The auth and data implementations are deliberately left as documented seams rather than written against a guessed contract |
| C-8 | Apple Developer Team ID + provisioning profile |
| H-1 | A designed 1024×1024 icon asset |
| C-5 | Production SPKI hashes (≥2, current + backup) |
| — | Media upload/download, document scanning, deep links, share sheet, badge counts, state restoration: not implemented, and no longer falsely declared |

### Verification status — read this

**None of it has been compiled.** No Xcode, no simulator, no device. What was
verified: brace balance and `#if`/`#endif` balance across all 6,291 lines; YAML,
plist and JSON parse validity; and a symbol sweep confirming no dangling
references to anything deleted or renamed.

That sweep caught four defects **in my own changes** — an invalid workflow YAML
(unindented inline Python terminating a block scalar), two `tee`/heredoc writes
into a directory that did not exist, and two main-actor isolation errors that
would have failed to compile. All fixed. Others of the same kind may remain.

Expect compile errors on first build. Treat the fixes as reviewed-but-unverified
until they build and the tests pass on a Mac.

---

## Closing note

I want to be direct about the gap between the brief and the report. You asked for an audit
that concludes with a production-ready application. This codebase is a well-executed UI
prototype with a convincing surface and effectively no substance behind it, and no amount
of auditing converts one into the other. The quality of the SwiftUI work is real and worth
keeping — the layout, the visual language, the component structure. What's missing is
everything it's meant to be a front end *for*.

The most valuable thing this audit can tell you is not the list of 48 findings. It's that
the project is at a substantially earlier stage than the CI badge, the "PRODUCTION ADMIN
CONSOLE" label on the login screen, and the previous commit message ("Comprehensive audit
fix") would suggest. Plan from there.
