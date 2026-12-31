<p align="center">
  <img src="docs/banner.svg" alt="Scurry: a white mouse trailing magenta light over deep purple" width="100%">
</p>

<p align="center">
  <b>Makes an ordinary mouse feel at home on a Mac.</b><br>
  Smooth scrolling, gestures, window snapping and macros, in a small private menu bar app.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-1.2.3-F000D8?style=flat-square&labelColor=35006F" alt="Version 1.2.3">
  <img src="https://img.shields.io/badge/macOS-14%2B-F000D8?style=flat-square&labelColor=35006F&logo=apple&logoColor=white" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon-arm64-F000D8?style=flat-square&labelColor=35006F" alt="Apple silicon">
  <img src="https://img.shields.io/badge/network-none-F000D8?style=flat-square&labelColor=35006F" alt="No network use">
  <img src="https://img.shields.io/badge/licence-all%20rights%20reserved-F000D8?style=flat-square&labelColor=35006F" alt="Licence: all rights reserved">
</p>
<p align="center">
  <img src="https://img.shields.io/badge/Swift-35006F?style=flat-square&logo=swift&logoColor=white" alt="Swift">
  <img src="https://img.shields.io/badge/SwiftUI-35006F?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/AppKit-35006F?style=flat-square&logo=apple&logoColor=white" alt="AppKit">
  <img src="https://img.shields.io/badge/Core%20Animation-35006F?style=flat-square&logo=apple&logoColor=white" alt="Core Animation">
  <img src="https://img.shields.io/badge/CryptoKit-35006F?style=flat-square&logo=apple&logoColor=white" alt="CryptoKit">
  <img src="https://img.shields.io/badge/IOKit-35006F?style=flat-square&logo=apple&logoColor=white" alt="IOKit">
  <img src="https://img.shields.io/badge/dependencies-0-35006F?style=flat-square" alt="No third-party dependencies">
</p>

<p align="center">
  <a href="#what-it-does">Features</a> ·
  <a href="#install">Install</a> ·
  <a href="#how-its-built">How it's built</a> ·
  <a href="#for-the-owner">For the owner</a> ·
  <a href="#security-and-privacy">Privacy</a> ·
  <a href="#licence">Licence</a>
</p>

<p align="center">
  <img src="docs/buttons.png" alt="The Buttons page: a mouse with strands of light running to each gesture" width="49%">
  <img src="docs/scrolling.png" alt="The Scrolling page: presets and the motion curve of one wheel notch" width="49%">
</p>
<p align="center">
  <img src="docs/panel-scroll.png" alt="Menu bar panel: scrolling" width="32%">
  <img src="docs/panel-pointer.png" alt="Menu bar panel: pointer speed" width="32%">
  <img src="docs/panel-buttons.png" alt="Menu bar panel: buttons" width="32%">
</p>

## What it does

| | |
|---|---|
| **Smooth scrolling** | Paced to your display, with Trackpad, Reading, Precise and Fast presets. Auto adjust keeps slow turns precise and lets quick flicks travel further. |
| **Edges like a Magic Mouse** | Pages stretch at the top and bottom and coast to a stop. Pull to refresh works in apps that support it. |
| **Buttons and gestures** | Choose what a click does, then hold and drag to go back and forward, switch desktops, snap windows or control media. Works with side buttons or just a middle button. |
| **Window snapping** | Halves, thirds, quarters, full screen or the next display. |
| **Pointer speed** | Up to five times the fastest setting in macOS, for your mouse only. |
| **Macros** | Chain shortcuts, apps and Apple Shortcuts. |
| **App profiles** | Different buttons or scrolling for each app. |
| **Mouse details** | Name, maker, connection, update rate and firmware, plus battery level for Bluetooth mice that share it. |
| **Menu bar panel** | The settings you change most, one click away. Right-click the icon for a plain menu. |

Your trackpad is left alone. Pointer speed works like changing DPI, but the DPI number itself is stored in the mouse, so only its own button or its maker's app can change that.

## Install

Scurry runs only on Macs the owner has approved. It needs macOS 14 or later on Apple silicon.

1. Unzip `Scurry.zip` and move Scurry to Applications.
2. Open it. macOS blocks it the first time because it isn't notarized by Apple. Go to System Settings > Privacy & Security and choose **Open Anyway**.
3. On the Approval page, enter your name, write a message if you like, and click **Email request** or **Copy request**.
4. When the owner replies with an approval code, copy it and click **Paste approval code**.
5. On the Home page, open Accessibility settings and allow Scurry.

You can hide the menu bar icon on the Home page. To get back to Scurry, open it again from Applications or Spotlight.

## How it's built

Scurry is a native Swift app with no third-party code. It builds with Apple's Command Line Tools alone, so Xcode isn't needed.

```mermaid
flowchart LR
    M([Mouse]) --> T[Event tap<br>wheel and extra buttons only]
    T --> R[Button recognizer]
    T --> S[Smooth scroller<br>one step per display frame]
    R --> A[Actions<br>shortcuts, snapping, macros]
    S --> P[Scroll phases<br>touch, lift, coast]
    A --> X([Your apps])
    P --> X
    C[(Settings<br>on this Mac)] --> R
    C --> S
    L{{Licence check<br>offline}} -. allows .-> T
```

| Part | Built with | Why |
|---|---|---|
| Interface | SwiftUI and AppKit | Native controls, with Liquid Glass on macOS 26 and later |
| Mouse input | Core Graphics event tap on its own thread | Drawing the window can never delay the mouse |
| Scrolling | An exact friction model, paced by the display | Feels the same at 60 Hz and 120 Hz and never overshoots |
| Home page motion | Core Animation | The system moves finished layers, so Scurry does almost no work |
| Pointer speed and mouse details | IOKit | Changes mice only, never the trackpad |
| Battery level | Core Bluetooth | Reads only a mouse that is already connected |
| Approvals | CryptoKit, Ed25519 signatures | Checked on the Mac, with no server |

```
Sources/ScurryCore      Logic with no interface: scrolling, gestures, snapping, licences
Sources/Scurry          The app: windows, menu bar panel, input and actions
Sources/scurry-license  The owner's command line tool
Tests/ScurryCoreTests   Tests for the logic
scripts                 Setup, build, approve, and draw the icon and banner
```

## For the owner

**To approve someone**, open the Admin page, paste their request code, choose how long the approval lasts and click **Approve**. Then click **Email code** or **Copy approval code** to reply. The page appears only on a Mac that has your private key.

| Task | Command |
|---|---|
| First-time setup (keys and certificate) | `scripts/setup-owner.sh` |
| Build the app | `scripts/build-app.sh` |
| Build a zip to share | `scripts/build-app.sh --zip` |
| Try the approval steps with a separate, unapproved copy | `scripts/build-app.sh --test` |
| Approve someone for a year | `scripts/approve.sh "Name" DEVICE-CODE` |
| Approve someone for 30 days | `scripts/approve.sh "Name" DEVICE-CODE 30` |
| Run the tests | `swift test` |
| Redraw the banner | `swift scripts/make-banner.swift` |

To have request emails addressed to you, enter your email on the Admin page before building. It's stored in `~/.scurry-keys`, added to the app when you build it, and never in the source.

> [!IMPORTANT]
> Your keys are in `~/.scurry-keys`, outside this repository. **Back that folder up and never share it.** Anyone who has it can approve users, and if you lose it you must issue every licence again.

## Security and privacy

| Scurry uses | Why |
|---|---|
| Wheel and extra buttons | To make them do what you choose |
| Which app is in front | To apply that app's settings |
| The front window's position | Only when you snap it |
| Keys in the shortcut recorder | Only while the recorder is open |
| Your mouse's details | To show them on the Pointer page |
| Bluetooth, if you allow it | Only to read your connected mouse's battery |

**The admin sees** the name and message someone sends, and a code for their Mac. **The admin can't see** clicks, scrolling, typing, screens, files, apps or settings, and can't control anyone's Mac.

- **No internet use.** Scurry has no networking code. People send their request to the owner themselves, from their own email or chat app.
- **Licences** are Ed25519 signatures tied to one Mac and checked offline.
- **The app** uses the Hardened Runtime with no exceptions, asks for no entitlements, and includes a privacy manifest. Its files are readable only by the current user.

<details>
<summary><b>What it doesn't have, and the limits of approval</b></summary>

- **Notarization.** This needs a paid Apple Developer account, so macOS warns people on first launch.
- **App Sandbox.** Sandboxed apps can't move other apps' windows, so Scurry can't use it or be sold on the Mac App Store.
- A licence can't be withdrawn before it expires, so use short periods for people you are unsure about.
- Expiry relies on the Mac's clock.
- Someone with the source code can remove the check and build their own copy. Give repository access only to people you trust, and send everyone else the zip.

</details>

## Design

One theme, **Depths**, set in Apple's own SF Pro and SF Mono, following Apple's [Human Interface Guidelines](https://developer.apple.com/design/).

| | Colour | Hex |
|---|---|---|
| ![](docs/base.png) | Deep Electric Purple | `#35006F` |
| ![](docs/surface.png) | Pure White | `#FFFFFF` |
| ![](docs/accent.png) | Neon Magenta Pink | `#F000D8` |

## Licence

Made by [Vijay Raj](https://vijayraj.vercel.app). © 2026 Vijay Raj, all rights reserved. Approved users may run Scurry on their approved Mac. Copying, changing or sharing it needs permission. See [LICENSE](LICENSE).
