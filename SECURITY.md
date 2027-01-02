<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/header-security-dark.svg"><img src="docs/header-security-light.svg" alt="Security" width="100%"></picture>
</p>

<p align="center">
  <a href="README.md"><img src="https://img.shields.io/badge/Scurry-F000D8?style=flat-square" alt="Scurry"></a>
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/Changelog-35006F?style=flat-square" alt="Changelog"></a>
  <a href="docs/roadmap.md"><img src="https://img.shields.io/badge/Roadmap-35006F?style=flat-square" alt="Roadmap"></a>
  <a href="docs/tested.md"><img src="https://img.shields.io/badge/Tested%20with-35006F?style=flat-square" alt="Tested with"></a>
  <a href="CONTRIBUTING.md"><img src="https://img.shields.io/badge/Contributing-35006F?style=flat-square" alt="Contributing"></a>
  <a href="SECURITY.md"><img src="https://img.shields.io/badge/Security-35006F?style=flat-square" alt="Security"></a>
</p>

## Report a problem

Please don't open a public issue. Use one of these instead:

- **On GitHub:** open the [Security tab](https://github.com/Vijayrajdev/Scurry/security) and click **Report a vulnerability**.
- **By email:** in Scurry, open **Support** and click **Email feedback**.

Include your Scurry and macOS versions, and the steps that show the problem. Scurry is one person's project, so a reply can take a few days.

## Which versions get fixes

Only the [latest release](https://github.com/Vijayrajdev/Scurry/releases/latest).

## What to know about Scurry

- It needs macOS's Accessibility permission, which is broad. It uses it to read the wheel and extra mouse buttons, press shortcuts and move windows. It doesn't receive your typing, left clicks or right clicks, except while you record a shortcut or test a key in its own window. macOS makes the key changes on the Keyboard page itself, and tells Scurry only when one of your shortcuts is pressed. If you turn on monitor keys, it also receives the Mac's special brightness, volume and media keys, but not ordinary ones.
- It controls monitors through parts of macOS that Apple doesn't document. It sends only standard monitor messages (DDC/CI), never updates a monitor's firmware, and remembers each monitor's first settings so they can be restored.
- It goes online only for updates. At most once a day, or when you click **Check now**, it asks GitHub's API for the newest version number, and uses only that number. You can turn this off on the General page. When you click **Update**, [Sparkle](https://sparkle-project.org) reads the signed list of versions from the product page and downloads the new one from GitHub. It installs it only if both carry the signature of the key built into your copy.
- It uses one entitlement, `com.apple.security.cs.disable-library-validation`. Scurry's certificate isn't from Apple, and without this macOS wouldn't let the app load its own copy of Sparkle. It also means macOS doesn't check who signed other libraries loaded into Scurry.
- It reads the trackpad through a part of macOS that Apple doesn't document, only while one of its trackpad gestures is on, and it keeps nothing.
- If you turn on Logitech extras, it talks to the mouse with Logitech's own messages (HID++). It changes only the gesture button, DPI and thumb wheel, puts them back when you turn it off, and never updates firmware.
- Other apps and websites can open `scurry://` links. They do nothing until you allow them, ask before anything that could leave a screen without a picture, and can't read or run anything.
- It isn't checked by Apple, so macOS shows a warning when you first open it. Download it only from [this repository's releases](https://github.com/Vijayrajdev/Scurry/releases). To check a download, compare its SHA-256 with the one GitHub shows beside the file: `shasum -a 256 Scurry.zip`
