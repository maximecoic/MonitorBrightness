# MonitorBrightness

A stripped-down, event-driven fork of [MonitorControl](https://github.com/MonitorControl/MonitorControl) focused on a single job: pressing **F1** and **F2** on an Apple keyboard to control the hardware brightness of the monitor under your mouse cursor, with the native macOS brightness HUD and zero background polling.

---

## What It Does

- **F1 / F2 Brightness Control**: Intercepts Apple keyboard brightness keys (`F1` / `F2`, plus `Option + Shift + F1/F2` for fine 1/64th steps) when at least one external display is connected.
- **Cursor-Targeted**: Adjusts the display currently under the mouse pointer (along with any displays actively mirroring it).
- **Hardware Brightness Only**:
  - **External DDC/CI monitors** on both Apple Silicon (`Arm64DDC` via `IOAVService`) and Intel Macs (`IntelDDC` via `IOI2CInterface`).
  - **Apple & built-in displays** via `DisplayServices`.
- **Native macOS OSD**: Shows the standard macOS brightness chiclets on the target display (supports both `OSD.framework` and macOS 26+ `OSDUIHelper` XPC).
- **Minimal Footprint**: Runs as a menu bar agent (`LSUIElement`) with a single **Quit** (`⌘Q`) item and near-zero idle CPU usage.

## What Was Stripped (vs. Upstream MonitorControl)

To keep the codebase tiny, predictable, and free of background overhead, the following subsystems were removed:

- Settings window, Storyboard UI, onboarding flow, menu sliders, and 21 localization bundles
- Background 0.1s–1.0s brightness polling loop and display brightness sync
- Software gamma-table dimming, screen-saver gamma enforcer window, window shade overlays, and smooth-transition timers
- Volume, mute, and contrast controls (`SimplyCoreAudio` removed)
- Custom keyboard shortcut recorder (`KeyboardShortcuts` and `Settings` removed)
- Sparkle auto-updater and internet access policy (`Sparkle` removed)
- Embedded `MonitorControlHelper` login-item target (replaced by native `SMAppService` on macOS 13+)

Only a single external Swift Package dependency remains: **[MediaKeyTap](https://github.com/MonitorControl/MediaKeyTap)**.

---

## Installation on macOS

### Prerequisites

- macOS 12.0 or newer (Apple Silicon or Intel)
- **Xcode** (available from the Mac App Store) to build the `.app` bundle from source

### Option A: Build and Install via Xcode (GUI)

1. Clone this repository and open the Xcode project:
   ```sh
   git clone https://github.com/maximecoic/MonitorBrightness.git
   cd MonitorBrightness
   open MonitorBrightness.xcodeproj
   ```
2. Wait for Xcode to resolve the single Swift Package dependency (**MediaKeyTap**). If it does not start automatically, choose **File → Packages → Resolve Package Versions**.
3. Select the **MonitorBrightness** scheme and your Mac as the destination, then choose **Product → Build** (`⌘B`) or **Product → Archive** to export a Release build.
   - If you do not have an Apple Developer signing team configured, set **Signing & Capabilities → Team** to **Sign to Run Locally** (or your personal team).
4. Locate the built `MonitorBrightness.app` (via **Product → Show Build Folder in Finder**, under `Products/Release/` or `Products/Debug/`) and drag it into `/Applications`.

### Option B: Build and Install via Terminal (`xcodebuild`)

If you just installed Xcode from the App Store, ensure `xcode-select` points to Xcode first:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -runFirstLaunch
```

Then clone and build:

```sh
git clone https://github.com/maximecoic/MonitorBrightness.git
cd MonitorBrightness

xcodebuild \
  -project MonitorBrightness.xcodeproj \
  -scheme MonitorBrightness \
  -configuration Release \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  build

cp -R build/Build/Products/Release/MonitorBrightness.app /Applications/
```

### First-Launch Setup

1. Open **MonitorBrightness** from `/Applications`.
   - If macOS warns about an unidentified/locally built app, right-click `MonitorBrightness.app` → **Open**, or run:
     ```sh
     xattr -cr /Applications/MonitorBrightness.app
     ```
2. Grant **Accessibility** permission when prompted (required for `CGEventTap` to intercept `F1`/`F2` keys):
   - Open **System Settings → Privacy & Security → Accessibility** and enable **MonitorBrightness**.
3. When prompted to **Launch MonitorBrightness Automatically?**, click **Launch at Login** (on macOS 13+, this registers the app directly via `SMAppService` so it restarts automatically after any reboot or crash recovery; on older macOS, add it under **System Settings → Users & Groups → Login Items**).
4. Move your mouse onto an external monitor and press **F1** / **F2** to test. Click the monochrome menu bar icon and select **Quit** (`⌘Q`) to exit.

---

## Display Compatibility Notes

- Most external monitors connected over **USB-C, DisplayPort, or HDMI** support hardware DDC/CI brightness (`VCP 0x10`). Make sure **DDC/CI** is enabled in your monitor's own on-screen menu.
- Because software gamma/shade dimming was intentionally removed, monitors or adapters that do not pass DDC/CI (such as DisplayLink docks, AirPlay/Sidecar virtual screens, or the built-in HDMI port on base M1 / entry M2 Macs) will not respond to `F1`/`F2`. Use a USB-C / DisplayPort connection on those Macs if possible.

---

## Credits & License

Forked from [MonitorControl](https://github.com/MonitorControl/MonitorControl) and licensed under the [MIT License](License.txt).

Upstream MonitorControl credits:
- [@waydabber](https://github.com/waydabber), [@the0neyouseek](https://github.com/the0neyouseek), [@JoniVR](https://github.com/JoniVR), [@alin23](https://github.com/alin23), [@mathew-kurian](https://github.com/mathew-kurian/), [@Tyilo](https://github.com/Tyilo/), [@Bensge](https://github.com/Bensge/), [@nhurden](https://github.com/nhurden/), [@kfix](https://github.com/kfix/ddcctl), [@reitermarkus](https://github.com/reitermarkus).
