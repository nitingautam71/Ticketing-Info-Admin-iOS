# Cloud Build Guide: How to Get the App on your iPhone from Windows

You can build and install the **Ticketing-Info Native iOS Admin App** directly onto your iPhone **without needing a Mac on your desk** by using free Cloud Build runners.

---

## ⚡ 3-Step Quick Start from Windows Command Prompt / PowerShell

### Step 1: Push Code to your GitHub Repository

Run these commands in PowerShell or Command Prompt inside `c:\Users\nitin\Desktop\Ticketing-info\Ticketing-info ios app`:

```powershell
git init
git add .
git commit -m "Build Production Native iOS Admin App for Ticketing-Info"
git branch -M main
git remote add origin https://github.com/YOUR_GITHUB_USERNAME/Ticketing-Info-Admin-iOS.git
git push -u origin main
```

---

### Step 2: Cloud Build Triggers Automatically (GitHub Actions)

1. Open your repository on **GitHub.com**.
2. Click on the **Actions** tab at the top.
3. You will see **iOS Native Admin Cloud Build & TestFlight Deployment** running automatically on Apple Silicon Cloud Macs (`macos-14`).
4. Wait ~2-3 minutes for the build to finish.

---

### Step 3: Download & Install on your iPhone

#### Option A: Direct `.ipa` Download from GitHub (Free)
1. Under the completed build job on GitHub, scroll down to **Artifacts**.
2. Download `TicketingInfoAdmin-iOS-App-Build.zip` which contains `TicketingInfoAdmin.ipa`.
3. Transfer the `.ipa` to your iPhone via iCloud Drive, AirDrop, or Diawi / AltStore / Sideloadly / InstallOnAir.

#### Option B: Automatic TestFlight Delivery (1-Tap Install)
1. In your GitHub repository **Settings > Secrets and Variables > Actions**, add your Apple Developer API Key:
   - `APP_STORE_CONNECT_API_KEY`
   - `APP_STORE_KEY_ID`
   - `APP_STORE_ISSUER_ID`
2. Go to **Actions > Run Workflow > Select TestFlight**.
3. The build will automatically appear in your **TestFlight** app on your iPhone! Open TestFlight and tap **Install**.
