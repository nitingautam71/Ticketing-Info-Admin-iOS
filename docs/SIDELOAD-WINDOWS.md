# Installing on your iPhone from Windows — free Apple ID

For a **free Apple ID** with no paid Apple Developer Program membership.

> If you have a paid membership ($99/year), ignore this file and use
> [`DISTRIBUTION.md`](DISTRIBUTION.md) instead — over-the-air install is
> considerably less hassle than what follows.

---

## Why not just use Xcode

Xcode is macOS-only. There is no Windows version and no supported way to run
one. That rules out the usual "connect the phone, press Run" flow entirely, and
it is why the build happens on GitHub's macOS runners instead.

What a free Apple ID *can* do is sign an app locally onto a device you own. That
signing has to happen on your machine, because it uses your Apple ID. So the
split is:

- **GitHub Actions** compiles the app and produces an **unsigned** `.ipa`.
- **Sideloadly**, on Windows, signs it with your Apple ID and installs it.

## What a free Apple ID costs you

These are Apple's limits, not choices made in this repo:

| Limit | Consequence |
|---|---|
| **Apps expire after 7 days** | The app stops launching. Re-sign it weekly with the same steps. |
| **3 sideloaded apps at once** | Per device. |
| **10 App IDs per 7 days** | Only matters if you change the bundle identifier repeatedly. |
| **No push notifications** | Not available at this tier at all. The push entitlement has been removed from the build for this reason. |
| **Re-signing needs the phone** | Over USB, or over Wi-Fi if you use AltStore/SideStore. |

The 7-day expiry is the one that will actually bother you. If it becomes
tedious, [AltStore or SideStore](https://altstore.io) automate the weekly
re-sign in the background over Wi-Fi; the paid membership raises it to a year.

---

## Step 1 — Install the drivers Sideloadly needs

Sideloadly talks to the phone through Apple's own device drivers, and it needs
the **desktop** versions, not the Microsoft Store ones. The Store builds are
sandboxed and Sideloadly cannot see them.

1. Uninstall "Apple Devices" / iTunes if you installed either from the
   Microsoft Store.
2. Install iTunes for Windows (64-bit) from Apple directly:
   <https://www.apple.com/itunes/download/win64>
3. Install iCloud for Windows from Apple directly (not the Store version).

You never have to open iTunes. Only its drivers are used.

## Step 2 — Install Sideloadly

From <https://sideloadly.io> — the official site, nowhere else. Sideloading
tools are a popular thing to trojan, and this one is about to hold your Apple ID.

## Step 3 — Enable Developer Mode on the iPhone

Required on iOS 16 and later; sideloaded apps will not launch without it.

1. Connect the iPhone over USB and tap **Trust** on the phone.
2. On the phone: **Settings → Privacy & Security → Developer Mode** → on.
3. The phone restarts and asks you to confirm after unlocking.

If Developer Mode is not listed, it appears only after a development-signed app
has been installed — do Step 5 first, then come back.

## Step 4 — Get the IPA

1. Go to the repository's **Actions** tab on GitHub.
2. Open the most recent successful **iOS Build & Test** run.
3. Download the **`TicketingInfoAdmin-unsigned-ipa`** artifact.
4. Unzip it. You want `TicketingInfoAdmin-unsigned.ipa`.

GitHub always wraps artifacts in a zip, so the download is a zip *containing*
the ipa. Extract it — do not hand the outer zip to Sideloadly.

## Step 5 — Sign and install

1. Connect the iPhone. Confirm Sideloadly shows it in the device dropdown.
2. Drag `TicketingInfoAdmin-unsigned.ipa` onto the Sideloadly window.
3. Enter your **Apple ID** in the Apple account field.
4. Press **Start**.
5. Enter your Apple ID password when prompted. With two-factor authentication
   on, you are then asked for the 6-digit code from your other Apple device.
6. Wait for **"Done"**.

Sideloadly creates a free provisioning profile for your personal team, rewrites
the bundle identifier if it has to, re-signs the app, and installs it.

**Apple ID advice:** this hands your Apple ID credentials to a third-party tool.
Sideloadly's stated behaviour is to send them only to Apple, but if you would
rather not, create a second Apple ID, add it to the same device, and use that
one purely for signing. It does not need to be the ID your iCloud data lives in.

## Step 6 — Trust the developer certificate

The app is installed at this point but will refuse to open.

1. On the phone: **Settings → General → VPN & Device Management**.
2. Under **Developer App**, tap your Apple ID.
3. Tap **Trust**, then confirm.

Now launch the app.

---

## Weekly re-signing

When the 7 days are up the app stops launching — silently, with no explanation.
Repeat Step 5. The app's data survives as long as the bundle identifier does not
change, so you will not be signed out of the admin panel.

---

## When it fails

| Symptom | Cause and fix |
|---|---|
| Sideloadly does not list the iPhone | Store version of iTunes/iCloud installed. Replace with the desktop versions from Step 1. |
| "Could not find iTunes / AppleMobileDeviceSupport" | Same cause. |
| `Provisioning profile failed qualification` | Free-team app limit reached. Delete another sideloaded app from the phone. |
| `This app cannot be installed because its integrity could not be verified` | The certificate is not trusted yet. Step 6. |
| App installs, then closes instantly on launch | Usually expiry, or Developer Mode off. Re-sign, and check Step 3. |
| `Unable to install — a valid provisioning profile for this executable was not found` | The IPA was built for the simulator. CI guards against this, so it should not happen; check the run's "Verify it is a device build" step. |
| `AMDeviceSecureInstallApplicationBundle failed 0xe8008015` | Signing did not include the device. Reconnect the phone and re-run Sideloadly. |
| 2FA code rejected repeatedly | Use an app-specific password from <https://account.apple.com> instead. |

---

## Once it is installed

The app opens to a **Face ID / passcode lock**, then the admin panel at
`ticketing-info.org/admin`. Sign in there with your admin password — the same
one the web panel uses. See [`../README.md`](../README.md) for what does and does
not work.
