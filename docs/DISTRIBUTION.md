# Installing on an iPhone — ad-hoc OTA

How to get a build onto a physical device from Windows, with no Mac.

> **Do not run this yet.**
>
> The app cannot authenticate anyone — there is no backend, and Release builds
> refuse every password by design. A build installed today would show a login
> screen that never opens. Wire the API first; see `README.md`.
>
> This document exists so the setup is ready when that lands. The CI job is
> manual-trigger-only for the same reason.

---

## What you're building

Ad-hoc distribution: a signed IPA that installs on **specifically registered
devices**, delivered over the air via a link opened in Safari on the phone.

Three constraints worth knowing before you pay for anything:

- **Every device must be registered by UDID before the build is signed.** Adding a
  device later means regenerating the profile and rebuilding. There is no way
  around this.
- **100 iPhones per membership year.** The count resets annually, but removing a
  device mid-year does not free the slot until renewal.
- **Profiles expire after 1 year.** When one expires, installed copies stop
  launching — not just stop installing. Diarise the renewal.

---

## Step 1 — Apple Developer Program

$99/year, at <https://developer.apple.com/programs/>. Individual enrolment is
usually same-day; organisation enrolment needs a D-U-N-S number and can take
one to two weeks.

Note your **Team ID** — 10 characters, shown in Membership Details.

## Step 2 — Collect device UDIDs

The UDID is a 25-character identifier (newer devices use an 8-4-16 dashed form).
It is not the serial number.

**On Windows, via Apple Devices:**

1. Install **Apple Devices** from the Microsoft Store (replaces iTunes).
2. Connect the iPhone, trust the computer.
3. Select the device → General.
4. Click the **serial number** — it cycles through UDID, ECID, and other
   identifiers. Copy the UDID.

**Without a computer:** open <https://get.udid.io> in Safari on the phone and
install the profile it offers. This hands your UDID to a third party — fine for
your own device, worth thinking about before asking colleagues to do it.

## Step 3 — Certificate and profile

All of this is browser-based at <https://developer.apple.com/account/resources>.
You need a Certificate Signing Request, which normally comes from Keychain Access
on a Mac. On Windows, generate it with OpenSSL:

```bash
openssl genrsa -out distribution.key 2048
openssl req -new -key distribution.key -out CertificateSigningRequest.certSigningRequest \
  -subj "/emailAddress=you@example.com, CN=Your Name, C=US"
```

Then:

1. **Identifiers** → register `org.ticketing-info.admin`. Enable Push
   Notifications (the entitlements file declares `aps-environment`).
2. **Devices** → add each UDID from step 2.
3. **Certificates** → new **Apple Distribution** → upload the `.certSigningRequest`
   → download `distribution.cer`.
4. **Profiles** → new **Ad Hoc** → select the App ID, the certificate, and the
   devices → download `.mobileprovision`.

Convert the certificate to the `.p12` that CI needs:

```bash
openssl x509 -in distribution.cer -inform DER -out distribution.pem -outform PEM
openssl pkcs12 -export -inkey distribution.key -in distribution.pem -out distribution.p12
# Set a strong export password — this becomes the P12_PASSWORD secret.
```

## Step 4 — Repository secrets

Settings → Secrets and variables → Actions.

| Secret | Value |
|---|---|
| `APPLE_TEAM_ID` | Your 10-character Team ID |
| `BUILD_CERTIFICATE_BASE64` | base64 of `distribution.p12` |
| `P12_PASSWORD` | The export password from step 3 |
| `PROVISIONING_PROFILE_BASE64` | base64 of the `.mobileprovision` |
| `KEYCHAIN_PASSWORD` | Any strong random string — a throwaway for the CI keychain |
| `OTA_BASE_URL` | HTTPS directory the IPA and manifest will be served from, **no trailing slash** |

Base64 encoding on Windows PowerShell:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("distribution.p12")) | Set-Clipboard
```

Then set `PROVISIONING_PROFILE_SPECIFIER` in `project.yml` to the profile's exact
name.

**Never commit the `.p12`, the `.key`, or the `.mobileprovision`.** They are
signing identity. Anyone holding them can ship software as you.

## Step 5 — Hosting

Both the IPA and the manifest must be served over **HTTPS with a publicly trusted
certificate**. A self-signed certificate fails with a generic "Cannot connect to
..." and no diagnostic — this is the most common way OTA setup goes wrong.

Any static host works. Cloudflare Pages, Netlify, GitHub Pages, or an S3 bucket
behind CloudFront are all fine. So is a directory on ticketing-info.org itself.

**Put it behind authentication.** A public URL hosting a signed internal admin
build is a bad idea even if installs are UDID-restricted — the IPA is
downloadable by anyone and can be unpacked and inspected. HTTP Basic auth in
front of the directory is enough.

## Step 6 — Build and install

1. Actions → **iOS Build & Test** → Run workflow.
2. Tick **"Also build a signed ad-hoc IPA for OTA install"**.
3. Download the `TicketingInfoAdmin-ota` artifact when it finishes.
4. Upload its three files — `.ipa`, `manifest.plist`, `index.html` — to
   `OTA_BASE_URL`.
5. Open `OTA_BASE_URL/index.html` **in Safari on the iPhone**. Chrome and Firefox
   on iOS cannot hand off to the installer.
6. Tap Install, then approve the developer under
   **Settings → General → VPN & Device Management**.

---

## When it fails

| Symptom | Cause |
|---|---|
| "Unable to Install" immediately | Device UDID not in the profile. Add it, regenerate, rebuild. |
| "Cannot connect to <host>" | Manifest or IPA not on HTTPS, or an untrusted certificate. |
| Nothing happens on tap | Not Safari, or the landing page itself is not HTTPS. |
| Installs, then "Untrusted Developer" | Approve under VPN & Device Management. |
| Was working, now won't launch | Provisioning profile expired. Rebuild with a fresh one. |
| CI fails at "Import signing assets" | Base64 secret truncated, or wrong `P12_PASSWORD`. |
| CI fails at "Verify the IPA is a device build" | A simulator slice got in. That guard exists precisely because the previous workflow shipped one. |

---

## Why not TestFlight

TestFlight is easier — no UDID registration, no hosting, no 100-device cap, and
installs through a real Apple app. It was not chosen here because it routes
through App Store Connect, which requires a 1024×1024 app icon that does not
exist yet (audit finding H-1), and it puts internal builds through Apple's
processing pipeline.

If UDID management becomes tedious, revisit it. The `archive` job already exports
with `method: ad-hoc`; switching means changing that to `app-store-connect`,
adding an upload step, and supplying the icon.
