# Ticketing-Info Admin — iOS

Internal admin console for ticketing-info.org. Distributed ad-hoc / MDM to staff
devices; **not** an App Store app.

> ## Sign-in works — through the web panel, not natively
>
> The app opens to a device lock, then hosts the real admin console at
> `ticketing-info.org/admin`. You sign in there, against the live server, with
> the same admin password the web panel uses.
>
> The **native** login path still refuses to authenticate, and that guard is
> still correct — see [Why native sign-in fails on purpose](#why-native-sign-in-fails-on-purpose).
>
> Read [`AUDIT_REPORT.md`](AUDIT_REPORT.md) before working on this codebase.

---

## Status

| Area | State |
|---|---|
| Build | ✅ Compiles; 35 tests pass in CI |
| Authentication | ✅ Via the web admin panel (cookie session, server-side) |
| Native authentication | ⛔ Blocked — the backend has no JSON auth API |
| Native dashboard / leads / bookings | ⛔ Blocked on the same; unreachable in the app |
| Security hardening | ✅ Applied |
| Accessibility | ✅ Applied |
| Navigation, error/empty/offline states | ✅ Applied |
| Code signing | ✅ Free Apple ID — see [`docs/SIDELOAD-WINDOWS.md`](docs/SIDELOAD-WINDOWS.md) |
| Push notifications | ⛔ Unavailable on a free personal team; entitlement removed |
| OTA distribution | ➖ Needs a **paid** membership — [`docs/DISTRIBUTION.md`](docs/DISTRIBUTION.md) |

### Why the app hosts the panel instead of native screens

The backend and the native client were built against incompatible ideas of what
authentication is.

`POST /api/admin/login` takes a **single shared password** and replies with an
httpOnly `admin_session` cookie. There is no bearer token, no refresh token, no
user object and no roles. `AuthenticationService` expects all four. Nothing can
bridge that without changing the backend.

Meanwhile the web panel already implements ~20 working pages — leads, bookings,
customers, analytics, blog, tasks, settings — against four partial native
screens. So the app presents the panel in a `WKWebView` with an HTTPS origin
allowlist, and authentication happens where it genuinely can.

> **Note on the session cookie.** The backend derives it as
> `SHA-256("ticketing-info-admin:" + ADMIN_PASSWORD)` — no nonce, no issue time,
> no server-side record. It is therefore *password-equivalent and never
> expires*: signing out clears the cookie but cannot revoke it, and a captured
> value stays valid until `ADMIN_PASSWORD` itself changes. Worth fixing on the
> backend before more people hold it.

### Why native sign-in fails on purpose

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

## Installing it

Built in GitHub Actions (there is no Mac in this setup, and Xcode is macOS-only),
signed on Windows with a free Apple ID:

1. **Actions → iOS Build & Test →** newest green run.
2. Download the **`TicketingInfoAdmin-unsigned-ipa`** artifact.
3. Sign and install it with Sideloadly — full walkthrough in
   [`docs/SIDELOAD-WINDOWS.md`](docs/SIDELOAD-WINDOWS.md).

Requires **iOS 17.0 or later**. Free-team builds **expire after 7 days** and must
be re-signed; that is Apple's limit, not a choice made here.

---

## What is still needed

1. **A JSON admin API** — if the native dashboard, leads and bookings screens are
   ever to work. Needs bearer tokens, a refresh flow, and a user object with
   roles. Then fill in `AppConfiguration`, implement
   `AuthenticationService.login`/`refresh`, and correct the request shapes in
   `LiveAdminRepository`. Until then those screens stay unreachable.
2. **A revocable session token** on the backend — see the note above. The current
   one cannot be invalidated.
3. **Certificate pins** — populate `AppConfiguration.pinnedPublicKeyHashes` using
   the `openssl` pipeline in [`docs/DISTRIBUTION.md`](docs/DISTRIBUTION.md).
   Supply **at least two** pins (current + backup) or certificate rotation will
   brick every installed client with no remote recovery.
4. **A paid Apple Developer membership** ($99/yr) — only if the 7-day expiry or
   the lack of push becomes worth paying to remove.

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

Note that `xcodegen` needs its `SettingPresets` on the path it resolves relative
to its own binary. Installing only the binary produces a project with **no
default build settings** — `PRODUCT_NAME` comes out empty, both test targets
build to the same path, and the build dies with `Multiple commands produce
.../PlugIns/.xctest`. That was the cause of the 7 consecutive CI failures.

The app routes to `AdminPanelView`, not to `LoginView`. The native login screen
and its `debug-only-local-access` sentinel still exist and are still tested, but
nothing presents them; see [Known gaps](#known-gaps). `SampleAdminRepository`
likewise only feeds screens that are no longer reachable — every screen using it
shows a purple **SAMPLE DATA** banner. If you ever see live-looking figures
without that banner and without a backend, something has regressed badly.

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

- **The native screens are unreachable.** `LoginView`, `MainTabView`,
  `DashboardView`, the module views and their view models all still compile and
  are still tested, but nothing routes to them. They are kept for the day a JSON
  API exists. Do not assume a change to them affects the running app.
- **Push notifications cannot work on this signing tier.**
  `PushNotificationManager` and the `AppDelegate` callbacks are intact, but the
  `aps-environment` entitlement and the `remote-notification` background mode
  have been removed because a free personal team cannot hold them. Restore both
  together with a paid membership.
- **The app lock is a convenience, not a boundary.** `AppLockView` uses
  `LAContext.evaluatePolicy`, which a patched binary defeats. It guards nothing
  the `admin_session` cookie in the WebKit container does not already expose.
  Deliberately unlike `KeychainManager.readBiometricProtected`, which is a real
  gate; do not conflate them.
- `SWIFT_STRICT_CONCURRENCY` is set to `minimal`. Raising it to `targeted` then
  `complete` is correct but will surface isolation warnings around the singletons.
  Do it where you can run the build.
- Media upload/download, document scanning, deep links, Universal Links, share
  sheet, badge counts and state restoration are **not implemented**. The audited
  build declared several of these in `Info.plist` without implementing them; those
  declarations have been removed rather than left as false advertising.
- No crash reporting is integrated, so production failures are currently invisible.
- Strings are not localised.
