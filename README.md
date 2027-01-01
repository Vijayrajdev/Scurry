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
- Scurry is free and open source. There's nothing to sign up for.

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

### 2. Turn it on

1. On the **Home** page, click **Open Accessibility settings**.
2. Switch on **Scurry** in the list. macOS requires this for any app that changes how a mouse works.

Scurry is ready when the Home page says it's on.

### 3. Make it yours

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
  <img src="docs/architecture.svg" alt="Your mouse's wheel and extra buttons go to Scurry, which runs only on your Mac. It turns them into smooth scrolling, shortcuts, window snapping and macros for your apps. Your settings are saved on your Mac, and nothing is sent over the internet." width="100%">
</p>

## Your privacy

- **Your settings, clicks and typing stay on your Mac.** There's no tracking.
- **Scurry doesn't use the internet.**
- **It doesn't record what you type or what's on your screen.** It reads keys only while you're recording a shortcut.
- **Feedback is up to you.** The Support page opens an email in your mail app, and nothing is sent until you send it.

The **Privacy** page in the app lists everything Scurry can access.

## If something isn't right

| Problem | What to do |
|---|---|
| macOS says "Apple could not verify" Scurry | Follow steps 3 to 5 of [Install it](#1-install-it). **Open Anyway** appears only for about an hour after you try to open the app, so try again if it's missing. |
| Scurry says it needs permission, but it's already on | In Accessibility settings, remove Scurry with the **−** button, then add it again. |
| The menu bar icon is missing | Open Scurry again from Applications, then turn on **Show icon in the menu bar** on the Home page. |
| One app should use the mouse without Scurry | On the **Apps** page, add the app and turn on **Turn Scurry off in this app**. |
| The mouse feels wrong | Click the menu bar icon and choose **Pause** to go back to normal. |

**To remove Scurry**, quit it and drag it from Applications to the Trash.

## Contributing

Ideas, bug reports and code are welcome. Start with the [contributing guide](CONTRIBUTING.md).

## Licence

Made by [Vijay Raj](https://vijayraj.vercel.app). Scurry is open source under the [MIT licence](LICENSE), so you can use, change and share it. The Scurry name and icon and the author's photo [aren't included](NOTICE).
