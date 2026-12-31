<p align="center">
  <img src="docs/contributing.svg" alt="Help Scurry run, in four steps. Pick an issue or idea, change it on your own fork, check it with the tests and a real mouse, and send a pull request." width="100%">
</p>

<p align="center">
  <b>Thanks for wanting to help.</b><br>
  You don't need to write code: a clear bug report or a good idea is just as useful.
</p>

<p align="center">
  <a href="https://github.com/Vijayrajdev/Scurry/issues/new"><img src="https://img.shields.io/badge/Report%20a%20bug-F000D8?style=for-the-badge" alt="Report a bug"></a>
  <a href="https://github.com/Vijayrajdev/Scurry/issues"><img src="https://img.shields.io/badge/Open%20issues-35006F?style=for-the-badge" alt="Open issues"></a>
</p>

## Report a bug

[Open an issue](https://github.com/Vijayrajdev/Scurry/issues/new) and include:

- what you did, what you expected and what happened
- your Scurry version, macOS version and mouse model
- a screenshot, if it's something you can see

Issues are public, so leave out approval links, request links and your email address. For a security problem, use **Email feedback** on the app's Support page instead.

## Change the code

For anything bigger than a small fix, open an issue first so we can agree on the approach before you spend time on it.

**You need** a Mac with Apple silicon, macOS 14 or later, and Apple's Command Line Tools (`xcode-select --install`). You don't need Xcode.

1. Fork the repository, then get your copy:

   ```sh
   git clone https://github.com/YOUR-NAME/Scurry.git
   cd Scurry
   git switch -c my-change
   ```

2. Make your change, then run the tests:

   ```sh
   swift test
   ```

3. Build the app and try it:

   ```sh
   scripts/build-app.sh
   open dist/Scurry.app
   ```

4. Push your branch and open a pull request. Say what changed and why, and add before and after screenshots if it affects how Scurry looks.

**Running your build**

- Quit your installed Scurry first, because only one copy can run at a time.
- Your build needs an approved Mac too. If yours isn't approved yet, send a request from the Approval page and mention that you're contributing.
- macOS may ask for Accessibility permission again after each build. If Scurry is already in the list, remove it and add it again.

## Find your way around

| Folder | What's there |
|---|---|
| `Sources/ScurryCore` | Logic with no interface: scrolling, gestures, snapping and approvals |
| `Sources/Scurry` | The app: windows, menu bar panel, mouse input and actions |
| `Tests/ScurryCoreTests` | Tests for the logic |
| `site` | The product page and its pictures |
| `scripts` | Building the app and drawing the icon, banner and diagrams |

## What makes a good change

- **Light.** Scurry should use almost no processor time when the mouse is still. Never do slow work in `InputEngine`, because it can delay the mouse.
- **Private.** No analytics, and no new use of the internet.
- **Self-contained.** Apple's frameworks only, with no third-party packages.
- **In the same style.** Take colours and text styles from `Theme.swift`, support Reduce Motion, and label controls for VoiceOver.
- **Tested.** Add a test when you change something in `ScurryCore`.
- **Focused.** One change per pull request.

Changes that remove or weaken the approval check won't be accepted.

## Licence

Scurry isn't open source. The [licence](LICENSE) lets you fork and change it to prepare a contribution, but not to share your own version. You keep the copyright in what you send, and you let Vijay Raj use it as part of Scurry.
