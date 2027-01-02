# Security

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
- It goes online only to ask GitHub's API for the newest version number, at most once a day, or when you click **Check now**. It uses only the number from the answer, never installs anything, and can be turned off on the General page.
- It isn't checked by Apple, so macOS shows a warning when you first open it. Download it only from [this repository's releases](https://github.com/Vijayrajdev/Scurry/releases). To check a download, compare its SHA-256 with the one GitHub shows beside the file: `shasum -a 256 Scurry.zip`
