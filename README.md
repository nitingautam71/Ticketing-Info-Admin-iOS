# Ticketing-Info Admin — iOS

Internal admin console for ticketing-info.org. Distributed ad-hoc / MDM to staff
devices; **not** an App Store app.

> ## ⚠️ Not usable yet
>
> This app **cannot sign anyone in.** That is deliberate and is the correct
> current behaviour — see [Status](#status).
>
> Read [`AUDIT_REPORT.md`](AUDIT_REPORT.md) before working on this codebase.

---

## Status

| Area | State |
|---|---|
| Authentication | ⛔ Blocked on the backend API contract |
| Dashboard / leads / bookings / telemetry data | ⛔ Blocked on the same |
| Security hardening | ✅ Applied |
| Accessibility | ✅ Applied |
| Navigation, error/empty/offline states | ✅ Applied |
| Build configuration | ⚠️ Applied, **unverified** — never compiled |
| Code signing | ⛔ Needs an Apple Developer Team ID |
| OTA distribution | ✅ Pipeline ready — see [`docs/DISTRIBUTION.md`](docs/DISTRIBUTION.md) |
| App icon | ➖ Not required for ad-hoc distribution |

### Why sign-in fails on purpose

The previous implementation accepted **any password of four or more characters**
and granted Super Admin, with no server involved at all:

```swift
// Removed. This was the entire authentication check.
guard password == "admin" || password == "admin123" || password.count >= 4 else { … }
```

It has been replaced with a gate that fails closed. Release builds refuse to
authenticate until `AppConfiguration.isBackendConfigured` is `true`, which
requires real endpoints. Debug builds accept one sentinel value
(`debug-only-local-access`) that is compiled out of Release entirely, and which
grants the *lowest*-privilege role rather than Super Admin.

**Do not set `isBackendConfigured = true` to make the app "work."** Nothing behind
it is implemented, and you will have restored the appearance of authentication
without the substance — which is the exact defect the audit was about.

---

## What is needed to unblock

1. **API documentation for ticketing-info.org** — base URL, auth scheme, endpoint
   paths, response shapes. Then fill in `AppConfiguration`, implement
   `AuthenticationService.login`/`refresh`, and correct the request shapes in
   `LiveAdminRepository`.
2. **Apple Developer Program + signing assets** — for installing on devices.
   Full walkthrough in [`docs/DISTRIBUTION.md`](docs/DISTRIBUTION.md), written for
   Windows (no Mac required).
3. **Certificate pins** — populate `AppConfiguration.pinnedPublicKeyHashes` using
   the `openssl` pipeline documented there. Supply **at least two** pins (current
   + backup) or certificate rotation will brick every installed client with no
   remote recovery.

---

## Getting started

```bash
brew install xcodegen        # or download from the XcodeGen releases page
xcodegen generate --spec project.yml
open TicketingInfoAdmin.xcodeproj
```

Only one project spec exists, at the repository root. If you find a second one,
delete it — two conflicting specs is what caused the CI and local builds to
disagree about what was being built.

In a Debug build, sign in with `debug-only-local-access`. Sample data is served
by `SampleAdminRepository` and every screen using it shows a purple
**SAMPLE DATA** banner. If you ever see live-looking figures without that banner
and without a backend, something has regressed badly.

---

## Architecture

```
TicketingInfoAdmin/TicketingInfoAdmin/
├── App/                 Entry point, AppDelegate, root routing
├── Core/
│   ├── Authentication/  Auth service, Keychain (biometry-gated), biometrics
│   ├── Configuration/   AppConfiguration — endpoints, pins, policy
│   ├── Network/         APIService, CertificatePinner, NetworkMonitor
│   ├── Notifications/   Push registration and routing
│   ├── Repositories/    AdminRepository protocol + live and sample impls
│   ├── Security/        Background-snapshot privacy overlay
│   ├── Utilities/       Locale-aware formatters
│   └── WebView/         SecureWebView with an HTTPS origin allowlist
├── Models/
├── ViewModels/
├── Views/
└── Resources/
```

**Data flows through `AdminRepository`.** Views and view models never construct
fixtures. `RepositoryFactory.make()` returns the sample repository only in DEBUG
builds without a backend; a Release build with no backend gets the live
repository, which throws and surfaces a visible error rather than silently
inventing figures.

---

## Security notes

Read these before changing anything in `Core/Authentication` or `Core/Network`.

- **Credentials are biometry-gated by the OS,** via a `SecAccessControl` with
  `.biometryCurrentSet`. Do not "simplify" this to an `LAContext.evaluatePolicy`
  check followed by an unprotected Keychain read — that is defeated by a patched
  binary, and it is what the audited code did.
- **No password is ever persisted.** Store refresh tokens, never passwords.
- **Certificate pinning runs after default trust evaluation, never instead of it.**
- **The WebView allowlists hosts.** Off-domain links go to Safari, where the user
  can see a real URL bar. Do not remove `decidePolicyFor`.
- **Logout clears `WKWebsiteDataStore`.** Without it the web session outlives the
  logout and can be restored on a shared device.
- **Never log tokens, notification payloads, or API response bodies.** Use
  `os.Logger` with `privacy: .private` for anything user-derived.

---

## Testing

```bash
xcodebuild test -project TicketingInfoAdmin.xcodeproj \
  -scheme TicketingInfoAdmin \
  -destination 'platform=iOS Simulator,name=iPhone 15'
```

Several tests are **regression guards on specific audit findings** and should not
be deleted or relaxed:

| Test | Guards |
|---|---|
| `testLoginRejectsArbitraryPasswords` | C-1 — the auth bypass |
| `testNoPlaintextPasswordIsEverStored` | C-2 — plaintext password at rest |
| `testDashboardMetricsRequiresEveryFieldWhenDecoding` | C-4 — defaults masking missing data |
| `testStopPollingPreventsFurtherFetches` | H-11 — unbounded timers |
| `testFlagEmojiHandlesMalformedCountryCodes…` | M-9 — force-unwrap crash |
| `testArbitraryPasswordDoesNotReachDashboard` (UI) | C-1 at the UI level |

---

## Known gaps

Tracked honestly rather than quietly:

- **Nothing here has been compiled.** The fixes were made in an environment
  without Xcode. All 7 CI runs of the previous workflow failed and the root cause
  was never determined. Expect to fix compile errors on first build.
- `SWIFT_STRICT_CONCURRENCY` is set to `minimal`. Raising it to `targeted` then
  `complete` is correct but will surface isolation warnings around the singletons.
  Do it where you can run the build.
- Media upload/download, document scanning, deep links, Universal Links, share
  sheet, badge counts and state restoration are **not implemented**. The audited
  build declared several of these in `Info.plist` without implementing them; those
  declarations have been removed rather than left as false advertising.
- No crash reporting is integrated, so production failures are currently invisible.
- Strings are not localised.
