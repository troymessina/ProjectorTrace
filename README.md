# Projector Trace

An iPhone/iPad drawing aid that projects an image onto your paper so you can trace it.

## Features

| Mode | How it works |
|------|--------------|
| **Camera Trace** | Live camera feed with the image laid over it at adjustable opacity. Put the device on a stand above your paper and draw while watching the screen. |
| **AR Trace** | ARKit finds a table, floor or wall and pins the image to it, so it stays in place even if the device moves. Tap to place, drag to move, pinch to resize, twist to rotate. |
| **Lightbox** | Full-brightness screen that works as a light table. Lay thin paper on the iPad and trace directly. |

Shared tools:
- Import from Photos, Files, or the clipboard.
- Styles: Photo, Gray, Contrast, **Lines** (turns photos into transparent line art, with a detail slider), and Invert.
- Opacity, horizontal flip, adjustable grid (2×2 to 12×12), reset.
- **Lock**: freezes the image and hides the controls. Hold the lock badge for 1 s to unlock. In Lightbox mode, the lock also blocks all touches.
- The screen stays awake while tracing.

Needs iOS/iPadOS 16 or later. AR mode needs an ARKit-capable device (any iPhone or iPad from the last several years).

## Developing on Windows

There's no Mac in this workflow. You edit Swift in VS Code (the Swift extension gives syntax highlighting), push to GitHub, and **GitHub Actions** builds the app on a macOS runner.

- `project.yml` is an [XcodeGen](https://github.com/yonaskolb/XcodeGen) spec. CI turns it into the `.xcodeproj`, so you never edit Xcode project files by hand. New `.swift` files under `ProjectorTrace/` are picked up automatically.
- `.github/workflows/ios-build.yml` builds on every push to `main` and on pull requests. You can also run it by hand from the Actions tab.

What you can't do on Windows: run the iOS Simulator or Xcode's debugger. You test by installing the build on a real device.

### First push

```bash
git remote add origin https://github.com/<you>/ProjectorTrace.git
git push -u origin main
```

Open the **Actions** tab. When the run finishes, download the **ProjectorTrace-unsigned-ipa** artifact.

## Installing on your iPhone/iPad

iOS only runs signed apps. You have two options.

### Option A: free (Apple ID + sideloading tool)
1. Download `ProjectorTrace-unsigned.ipa` from the Actions run.
2. Install it with [Sideloadly](https://sideloadly.io) or [AltStore](https://altstore.io) on your Windows PC. Each re-signs the app with your free Apple ID.
3. On the device, turn on **Settings → Privacy & Security → Developer Mode**, then trust your Apple ID under **Settings → General → VPN & Device Management**.

Free signing expires after **7 days** (reinstall to renew), and you can have at most 3 sideloaded apps.

### Option B: Apple Developer Program ($99/yr), signed builds from CI
1. In the Apple Developer portal, create:
   - an App ID, e.g. `com.yourname.projectortrace`
   - an **Apple Distribution** certificate, exported as a `.p12` with a password
   - an **Ad Hoc** provisioning profile for that App ID that lists your devices' UDIDs
   You can make the certificate's signing request without a Mac using OpenSSL. See Apple's docs or any "create iOS certificate on Windows" guide.
2. In GitHub, go to **Settings → Secrets and variables → Actions** and add:

   | Secret | Value |
   |--------|-------|
   | `BUILD_CERTIFICATE_BASE64` | `base64 -w0 cert.p12` |
   | `P12_PASSWORD` | the .p12 password |
   | `BUILD_PROVISION_PROFILE_BASE64` | `base64 -w0 profile.mobileprovision` |
   | `KEYCHAIN_PASSWORD` | any random string |

   | Variable | Value |
   |----------|-------|
   | `BUNDLE_ID` | your App ID, e.g. `com.yourname.projectortrace` |
   | `EXPORT_METHOD` *(optional)* | `release-testing` (ad hoc, the default), `debugging`, or `app-store-connect` |

3. Push. The workflow also uploads **ProjectorTrace-signed-ipa**. Install it with Apple Configurator, Sideloadly, or a link from a service such as Diawi. With an App Store Connect setup you can go on to TestFlight.

## Project layout

```
project.yml                     XcodeGen spec (targets, Info.plist keys)
.github/workflows/ios-build.yml CI build + optional signing
ProjectorTrace/
  App/ProjectorTraceApp.swift   entry point
  Model/TraceSession.swift      shared state (image, filter, opacity, transform, lock)
  Model/ImageProcessor.swift    Core Image filters, grid compositing
  Views/HomeView.swift          import + mode picker
  Views/TraceScreen.swift       full-screen tracing surface, gestures, lock
  Views/ControlsPanel.swift     opacity/style/flip/grid controls
  Views/CameraView.swift        AVFoundation camera preview
  Views/ARTraceView.swift       ARKit/SceneKit surface anchoring
  Assets.xcassets               app icon (add a 1024×1024 PNG) and accent color
```

## Ideas for later
- Time-lapse recording of the drawing (ReplayKit or AVAssetWriter)
- Saving recent images and their positions
- Perspective/keystone correction in camera mode
- Splitting an image into tiles for large murals
