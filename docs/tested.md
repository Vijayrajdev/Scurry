<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="header-tested-dark.svg"><img src="header-tested-light.svg" alt="What Scurry has been tested with" width="100%"></picture>
</p>

<p align="center">
  <a href="../README.md"><img src="https://img.shields.io/badge/Scurry-F000D8?style=flat-square" alt="Scurry"></a>
  <a href="../CHANGELOG.md"><img src="https://img.shields.io/badge/Changelog-35006F?style=flat-square" alt="Changelog"></a>
  <a href="roadmap.md"><img src="https://img.shields.io/badge/Roadmap-35006F?style=flat-square" alt="Roadmap"></a>
  <a href="tested.md"><img src="https://img.shields.io/badge/Tested%20with-35006F?style=flat-square" alt="Tested with"></a>
  <a href="../CONTRIBUTING.md"><img src="https://img.shields.io/badge/Contributing-35006F?style=flat-square" alt="Contributing"></a>
  <a href="../SECURITY.md"><img src="https://img.shields.io/badge/Security-35006F?style=flat-square" alt="Security"></a>
</p>

Scurry is made to work with any mouse, most monitors and any keyboard, on macOS 14 or later. This page lists only what someone has actually tried. Yours isn't here? [Tell us how it went](https://github.com/Vijayrajdev/Scurry/issues/new?template=tester.yml), or add a line with a pull request.

## By the author

| What | Tried with | Result |
|---|---|---|
| macOS | 27.3.1 | Works, including pages that stretch at the edges |
| Mac | MacBook Air with M4 | Works |
| Monitor | LG Full HD, 1920 × 1080 | Answers through its cable for brightness, contrast, volume, colours and input |

The code is also built and tested by GitHub on macOS 26 for every change.

## Still needs a tester

These are built and covered by tests where possible, but nobody has confirmed them on real hardware yet.

| What | You need |
|---|---|
| Logitech extras | An MX mouse, by Bluetooth or a receiver |
| Extra brightness | A 14- or 16-inch MacBook Pro with Apple silicon |
| Sharp sizes | A 1440p, ultrawide or 4K monitor |
| macOS 14 and 15 | A Mac that still runs them |
| Two or more external monitors | A Mac that supports them |
| Translations | Someone who speaks Chinese, French, German, Hindi, Japanese, Spanish or Tamil |

## How to test a device

About ten minutes. Note your Scurry and macOS versions first.

**A mouse**
1. Press every button on the **Buttons** page with **Find mine**. Are all of them found?
2. Scroll a long web page slowly, then flick. Does it glide, and stop where you expect?
3. Hold a side button and drag left, right, up and down.
4. Put the Mac to sleep, wake it and try again.
5. For Logitech extras: change the DPI, press the gesture button, and turn the thumb wheel. Then turn the extras off. Is everything as before?

**A monitor**
1. Move **Brightness**, **Contrast** and **Volume** on the **Displays** page.
2. Click **Check**. Does it say the right resolution and refresh rate?
3. Under **Options**, choose a sharp size, then wait 15 seconds without clicking. Does it go back?
4. Disconnect the display from Scurry, then press **⌃⌥⌘0**.
5. Put the Mac to sleep and wake it. Do your levels come back?

**A keyboard**
1. Turn on **Swap Alt and the Windows key** and try ⌘C and ⌘V.
2. Turn on **Use F1 to F12 as on a MacBook** and press each of them.
3. Unplug it and connect it again. Are your changes still there?
