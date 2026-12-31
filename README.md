<p align="center">
  <img src="docs/banner.png" alt="Scurry: a white mouse trailing magenta light over deep purple" width="100%">
</p>

<p align="center">
  <b>Makes an ordinary mouse feel at home on a Mac.</b><br>
  Smooth scrolling, gestures, window snapping and macros, in a small private menu bar app.
</p>

<p align="center">
  <img src="docs/buttons.png" alt="The Buttons page: a mouse with strands of light running to each gesture" width="49%">
  <img src="docs/scrolling.png" alt="The Scrolling page: the motion curve of one wheel notch" width="49%">
</p>

Needs macOS 14 or later on Apple silicon. The sidebar and buttons use Liquid Glass on macOS 26 and later, and standard translucency before that.

## What it does

- **Smooth scrolling** paced to your display, with Trackpad, Reading, Precise and Fast presets, and an Auto adjust that keeps slow turns precise and lets quick flicks travel further. Your trackpad is left alone
- **Button remapping** for the middle and side buttons: choose a click, then one of four ready-made sets for hold and drag. Double-click, hold and single directions are under More options
- **Gestures** for Spaces, Mission Control and App Exposé
- **Window snapping** to halves, thirds, quarters, full screen or the next display
- **Macros** that chain shortcuts, apps and Apple Shortcuts
- **App profiles** with different settings for each app

## Install (approved users)

1. Unzip `Scurry.zip` and move Scurry to Applications.
2. Open it. macOS blocks it the first time because it isn't notarized by Apple. Go to System Settings > Privacy & Security and choose **Open Anyway**.
3. On the Approval page, enter your name and send your request.
4. On the Home page, open Accessibility settings and allow Scurry. It turns on once you're approved.

## For the owner

**To approve someone**, open the Admin page, choose how long the approval lasts and click Approve. The page appears only on a Mac that has your private key. You can also paste a request code there, or use the commands below.

Only the Xcode Command Line Tools are needed to build. To show email buttons in the app, set `SCURRY_ADMIN_EMAIL` in your shell before building. The address isn't stored in the source.

| Task | Command |
|---|---|
| First-time setup (keys and certificate) | `scripts/setup-owner.sh` |
| Build the app | `scripts/build-app.sh` |
| Build a zip to share | `scripts/build-app.sh --zip` |
| Approve someone for a year | `scripts/approve.sh "Name" DEVICE-CODE` |
| Approve someone for 30 days | `scripts/approve.sh "Name" DEVICE-CODE 30` |
| Run the app tests | `swift test` |
| Run the mailbox tests | `cd mailbox && npm test` |

Your keys are in `~/.scurry-keys`, outside this repository. **Back that folder up and never share it.** Anyone who has it can approve users, and if you lose it you must issue every licence again.

### Set up the mailbox

Requests travel through a small service in [`mailbox/`](mailbox), which you host on Vercel. Until it is set up, the app offers copy and paste instead.

1. In Vercel, import this repository as a new project and set **Root Directory** to `mailbox`.
2. In the project's Storage tab, add an Upstash Redis database and connect it.
3. Redeploy, then put `https://YOUR-PROJECT.vercel.app/api/mailbox` in `Sources/Scurry/Links.swift` as `mailbox` and rebuild the app.

## Security and privacy

| Scurry uses | Why |
|---|---|
| Wheel and extra buttons | To make them do what you choose |
| Which app is in front | To apply that app's settings |
| The front window's position | Only when you snap it |
| Keys in the shortcut recorder | Only while the recorder is open |
| The internet | Only to send an approval request, collect the answer, and load the owner's inbox |

**The admin sees** the name someone types and a code for their Mac. **The admin can't see** clicks, scrolling, typing, screens, files, apps or settings, and can't control anyone's Mac.

- **Requests** are encrypted on the sender's Mac (HPKE) and only the owner's key opens them. Answers open only on the Mac that asked. The mailbox stores scrambled data for up to 30 days, and a hash of the sender's internet address for an hour to limit abuse.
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

## Credits

Made by [Vijay Raj](https://github.com/Vijayrajdev). Inspired by [Mac Mouse Fix](https://github.com/noah-nuebling/mac-mouse-fix) by Noah Nuebling. This is a separate app, written from scratch, and is not affiliated with it.
