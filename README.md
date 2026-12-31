<p align="center">
  <img src="docs/banner.svg" alt="Scurry: a white mouse trailing magenta light over deep purple" width="100%">
</p>

<p align="center">
  <b>Makes an ordinary mouse feel at home on a Mac.</b><br>
  Smooth scrolling, gestures and window snapping, from a small menu bar app.
</p>

<p align="center">
  <a href="https://github.com/Vijayrajdev/Scurry/releases/latest"><img src="https://img.shields.io/badge/Download-Scurry-F000D8?style=for-the-badge&labelColor=35006F&logo=apple&logoColor=white" alt="Download Scurry"></a>
  <a href="https://vijayrajdev.github.io/Scurry/"><img src="https://img.shields.io/badge/Visit-Product%20page-35006F?style=for-the-badge&labelColor=F000D8" alt="Visit the product page"></a>
</p>
<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-F000D8?style=flat-square&labelColor=35006F" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/chip-Apple%20silicon-F000D8?style=flat-square&labelColor=35006F" alt="Apple silicon">
  <img src="https://img.shields.io/badge/price-free-F000D8?style=flat-square&labelColor=35006F" alt="Free">
  <img src="https://img.shields.io/badge/tracking-none-F000D8?style=flat-square&labelColor=35006F" alt="No tracking">
  <img src="https://img.shields.io/badge/built%20with-Swift-F000D8?style=flat-square&labelColor=35006F&logo=swift&logoColor=white" alt="Built with Swift">
</p>

<p align="center">
  <img src="site/buttons.jpg" alt="The Buttons page, where you choose what each mouse button does" width="49%">
  <img src="site/scrolling.jpg" alt="The Scrolling page, with four presets" width="49%">
</p>

## What you get

- **Smooth scrolling**, with Trackpad, Reading, Precise and Fast presets.
- **Buttons and gestures.** Hold a mouse button and drag to go back and forward, switch desktops, snap windows or control media. It works even if your mouse only has a middle button.
- **Pointer speed** up to five times the fastest macOS setting.
- **Macros**, and different settings for each app.

Your trackpad keeps working as it always has.

## Before you start

- You need a Mac with **Apple silicon** (M1 or later) and **macOS 14** or later. To check, open the Apple menu and choose **About This Mac**.
- Scurry is free, but **the owner approves each Mac**. You send a request from the app and get a link back, so allow some time for the reply.

## Set up Scurry

### 1. Install it

1. Download `Scurry.zip` from the [latest release](https://github.com/Vijayrajdev/Scurry/releases/latest).
2. Double-click the file to unzip it, then drag **Scurry** into your **Applications** folder.
3. Open Scurry. macOS says **Apple could not verify** that it's free of malware. Click **Done**, not **Move to Trash**.
4. Open **System Settings > Privacy & Security** and scroll down to **Security**. Next to the message about Scurry, click **Open Anyway**.
5. Confirm with your password or Touch ID, then click **Open Anyway** again if macOS asks.

> [!NOTE]
> **Why does macOS show this warning?** Apple checks apps only from developers in its paid program, and Scurry isn't in it. The warning doesn't mean macOS found a problem. Download Scurry only from [this page](https://github.com/Vijayrajdev/Scurry/releases/latest), so you know you have the real one.
>
> You'll need to do steps 3 to 5 again each time you download a new version.

### 2. Get approved

1. In Scurry, open the **Approval** page. Enter your name, your email and a short message.
2. Click **Email request**, then send the email that opens. You can also click **Copy request** and send it to the owner another way.
3. When the reply arrives, click the link in it on the same Mac, then click **Open Scurry**. That's it.

### 3. Turn it on

1. On the **Home** page, click **Open Accessibility settings**.
2. Switch on **Scurry** in the list. macOS requires this for any app that changes how a mouse works.

Scurry is ready when the Home page says it's on.

### 4. Make it yours

1. On **Scrolling**, pick the preset that feels best.
2. On **Buttons**, choose a mouse button and what holding and dragging it does.
3. On **Pointer**, choose a speed.
4. On **Home**, turn on **Open Scurry at login** if you want it every day.

After that, click the mouse icon in the menu bar to change the main settings.

<p align="center">
  <img src="site/panel-scroll.png" alt="Menu bar panel: scrolling" width="32%">
  <img src="site/panel-pointer.png" alt="Menu bar panel: pointer speed" width="32%">
  <img src="site/panel-buttons.png" alt="Menu bar panel: buttons" width="32%">
</p>

## How it works

<p align="center">
  <img src="docs/architecture.svg" alt="Your mouse's wheel and extra buttons go to Scurry, which runs only on your Mac. It turns them into smooth scrolling, shortcuts, window snapping and macros for your apps. Your settings are saved on your Mac, and your approval is checked about once an hour." width="100%">
</p>

## Your privacy

- **Your settings, clicks and typing stay on your Mac.** There's no tracking.
- **Scurry goes online for one thing.** About once an hour it downloads a small public list from GitHub to check that your approval is still valid. It sends nothing about you, though GitHub sees your internet address, as any website does. You can be offline for up to 14 days.
- **It doesn't record what you type or what's on your screen.** It reads keys only while you're recording a shortcut.
- **The owner sees only what you send:** your name, your email, your message and a code for your Mac.

The **Privacy** page in the app lists everything Scurry can access.

## If something isn't right

| Problem | What to do |
|---|---|
| macOS says "Apple could not verify" Scurry | Follow steps 3 to 5 of [Install it](#1-install-it). **Open Anyway** appears only for about an hour after you try to open the app, so try again if it's missing. |
| The approval link doesn't open Scurry | Copy the whole message. In Scurry, open **Approval** and click **Paste approval**. |
| Scurry says the approval is for a different Mac | An approval works only on the Mac that sent the request, so send a new request from this one. |
| Scurry says it can't check your approval | Connect to the internet, open **Approval** and click **Check now**. |
| Scurry says it needs permission, but it's already on | In Accessibility settings, remove Scurry with the **−** button, then add it again. |
| The menu bar icon is missing | Open Scurry again from Applications, then turn on **Show icon in the menu bar** on the Home page. |
| The mouse feels wrong | Click the menu bar icon and choose **Pause** to go back to normal. |

**To remove Scurry**, quit it and drag it from Applications to the Trash.

## Contributing

Ideas, bug reports and code are welcome. Start with the [contributing guide](CONTRIBUTING.md).

## Licence

Made by [Vijay Raj](https://vijayraj.vercel.app). © 2026 Vijay Raj, all rights reserved. You can use Scurry for free on an approved Mac. You may read the source code, and change it to contribute. Any other copying or sharing needs permission. See [LICENSE](LICENSE).
