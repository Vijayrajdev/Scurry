<p align="center">
  <img src="docs/banner.png" alt="Scurry: a white mouse trailing magenta light over deep purple" width="100%">
</p>

<p align="center">
  <b>Makes an ordinary mouse feel at home on a Mac.</b><br>
  Smooth scrolling, gestures, window snapping and macros, in a small private menu bar app.
</p>

<p align="center">
  <img src="docs/buttons.png" alt="The Buttons page: a mouse with strands of light running to each gesture" width="49%">
  <img src="docs/scrolling.png" alt="The Scrolling page: presets and the motion curve of one wheel notch" width="49%">
  <img src="docs/pointer.png" alt="The Pointer page: details of the connected mouse and pointer speed" width="98%">
</p>

Needs macOS 14 or later on Apple silicon. The navbar and buttons use Liquid Glass on macOS 26 and later, and standard translucency before that.

## What it does

- **Smooth scrolling** paced to your display, with Trackpad, Reading, Precise and Fast presets, and an Auto adjust that keeps slow turns precise and lets quick flicks travel further. Your trackpad is left alone
- **Edges like a Magic Mouse:** pages stretch at the top and bottom, coast to a stop, and pull to refresh works in apps that support it. You can turn this off on the Scrolling page
- **Pointer speed** for your mouse only, beyond the fastest setting in macOS. It works like changing DPI. The DPI number itself is stored in the mouse, so only its own button or its maker's app can change that
- **Mouse details:** name, maker, connection, update rate, firmware and, for Bluetooth mice that share it, battery level
- **Button remapping** for the middle and side buttons: choose a click, then one of four ready-made sets for hold and drag. Works with side buttons or just a middle button. Double-click, hold and single directions are under More options
- **Gestures** for Spaces, Mission Control and App Exposé
- **Window snapping** to halves, thirds, quarters, full screen or the next display
- **Macros** that chain shortcuts, apps and Apple Shortcuts
- **App profiles** with different settings for each app
- **Menu bar panel** with pages for status, scrolling, pointer speed and buttons. Right-click the icon for a plain menu

## Install (approved users)

1. Unzip `Scurry.zip` and move Scurry to Applications.
2. Open it. macOS blocks it the first time because it isn't notarized by Apple. Go to System Settings > Privacy & Security and choose **Open Anyway**.
3. On the Approval page, enter your name, write a message if you like, and click **Email request** or **Copy request**. When the owner replies with an approval code, copy it and click **Paste approval code**.
4. On the Home page, open Accessibility settings and allow Scurry. It turns on once it's both approved and allowed.

You can hide the menu bar icon on the Home page. To get back to Scurry, open it again from Applications or Spotlight.

## For the owner

**To approve someone**, open the Admin page, paste their request code, choose how long the approval lasts and click Approve. Then click **Email code** or **Copy approval code** to reply. The page appears only on a Mac that has your private key. You can also use the commands below.

Only the Xcode Command Line Tools are needed to build. To have request emails addressed to you, enter your email on the Admin page before building. It's stored in `~/.scurry-keys`, added to the app when you build it, and never in the source.

| Task | Command |
|---|---|
| First-time setup (keys and certificate) | `scripts/setup-owner.sh` |
| Build the app | `scripts/build-app.sh` |
| Build a zip to share | `scripts/build-app.sh --zip` |
| Approve someone for a year | `scripts/approve.sh "Name" DEVICE-CODE` |
| Approve someone for 30 days | `scripts/approve.sh "Name" DEVICE-CODE 30` |
| Try the approval steps yourself with a separate, unapproved copy | `scripts/build-app.sh --test` |
| Run the app tests | `swift test` |

Your keys are in `~/.scurry-keys`, outside this repository. **Back that folder up and never share it.** Anyone who has it can approve users, and if you lose it you must issue every licence again.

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

### What it doesn't have

- **Notarization.** This needs a paid Apple Developer account, so macOS warns people on first launch.
- **App Sandbox.** Sandboxed apps can't move other apps' windows, so Scurry can't use it or be sold on the Mac App Store.

### Limits of approval

- A licence cannot be withdrawn before it expires, so use short periods for people you are unsure about.
- Expiry relies on the Mac's clock.
- Someone with the source code can remove the check and build their own copy. Give repository access only to people you trust, and send everyone else the zip.

## Design

One theme, **Depths**, set in Apple's own SF Pro and SF Mono, following Apple's [Human Interface Guidelines](https://developer.apple.com/design/).

| | Colour | Hex |
|---|---|---|
| ![](docs/base.png) | Deep Electric Purple | `#35006F` |
| ![](docs/surface.png) | Pure White | `#FFFFFF` |
| ![](docs/accent.png) | Neon Magenta Pink | `#F000D8` |

## Licence

Made by [Vijay Raj](https://vijayraj.vercel.app). © 2026 Vijay Raj, all rights reserved. Approved users may run Scurry on their approved Mac. Copying, changing or sharing it needs permission. See [LICENSE](LICENSE).
