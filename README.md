# Scurry

A small, private menu bar app that makes an ordinary mouse feel at home on a Mac. It needs macOS 14 or later on Apple silicon. The sidebar and buttons use Liquid Glass on macOS 26 and later, and standard translucency before that.

## What it does

- **Smooth scrolling** paced to your display, with speed, feel and direction settings that leave the trackpad alone
- **Button remapping** for the middle and side buttons: click, double-click, hold, and hold + drag in four directions
- **Gestures** for Spaces, Mission Control and App Exposé
- **Window snapping** to halves, thirds, quarters, full screen or the next display
- **Macros** that chain shortcuts, apps and Apple Shortcuts
- **App profiles** with different settings for each app

## Install (approved users)

1. Unzip `Scurry.zip` and move Scurry to Applications.
2. Open it. macOS will block it the first time because it is not notarized by Apple. Go to System Settings > Privacy & Security and choose **Open Anyway**.
3. On the Approval page, enter your name, copy the request and send it to the owner.
4. Copy the reply you get back and choose **Paste approval code**.
5. On the Home page, open Accessibility settings and allow Scurry.

## For the owner

**To approve someone**, open the Admin page in the app, paste their request, choose how long it lasts and send back the approval code. The page appears only on a Mac that has your private key. The commands below do the same from a terminal.

Set your Buy Me a Coffee and feedback addresses in `Sources/Scurry/Links.swift`. Only the Xcode Command Line Tools are needed to build.

| Task | Command |
|---|---|
| First-time setup (keys and certificate) | `scripts/setup-owner.sh` |
| Build the app | `scripts/build-app.sh` |
| Build a zip to share | `scripts/build-app.sh --zip` |
| Approve someone for a year | `scripts/approve.sh "Name" DEVICE-CODE` |
| Approve someone for 30 days | `scripts/approve.sh "Name" DEVICE-CODE 30` |
| Run the tests | `swift test` |

Your keys are in `~/.scurry-keys`, outside this repository. **Back that folder up and never share it.** Anyone who has it can approve users, and if you lose it you must issue every licence again.

## Security

- The app listens for wheel and extra-button events only. It does not see left clicks, right clicks or typing. The one exception is the shortcut recorder, which reads keys while its sheet is open and Scurry is in front.
- It has no network code. Links open in your browser, and feedback is sent only when you post it.
- Each licence is an Ed25519 signature tied to one Mac and is checked offline.

### Limits of approval

- A licence cannot be withdrawn before it expires, so use short periods for people you are unsure about.
- Expiry relies on the Mac's clock.
- Someone with the source code can remove the check and build their own copy. Give repository access only to people you trust, and send everyone else the zip.

## Credits

Made by [Vijay Raj](https://github.com/Vijayrajdev). Inspired by [Mac Mouse Fix](https://github.com/noah-nuebling/mac-mouse-fix) by Noah Nuebling. This is a separate app, written from scratch, and is not affiliated with it.
