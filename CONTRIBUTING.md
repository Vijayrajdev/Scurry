<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/contributing-dark.svg"><img src="docs/contributing-light.svg" alt="A flowchart. If you found a bug or have an idea, open an issue. If you want to change the code, go ahead with a small fix, or agree on anything bigger in an issue first. Fork Scurry, make your change, run the tests until they pass and try it on your Mac. Then send a pull request. GitHub runs the tests and builds the app, and once the change is ready it becomes part of a coming release." width="100%"></picture>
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

Issues are public, so leave out your email address and other personal details. For a security problem, follow the [security policy](SECURITY.md) instead.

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

4. Push your branch and open a pull request. Say what changed and why, and add before and after screenshots if it affects how Scurry looks. GitHub runs the tests and builds the app for you.

**Running your build**

- Quit your installed Scurry first, because only one copy can run at a time.
- macOS may ask for Accessibility permission again after each build. If Scurry is already in the list, remove it and add it again.

## Find your way around

| Folder | What's there |
|---|---|
| `Sources/ScurryCore` | Logic with no interface: scrolling, gestures, snapping, macros and keyboard layouts |
| `Sources/Scurry` | The app: windows, menu bar panel, mouse input and actions |
| `Tests/ScurryCoreTests` | Tests for the logic |
| `site` | The product page and its pictures |
| `scripts` | Building the app and drawing the icon and diagrams |

## What makes a good change

- **Light.** Scurry should use almost no processor time when the mouse is still. Never do slow work in `InputEngine`, because it can delay the mouse.
- **Private.** No analytics. Scurry goes online only to check for a new version, so please don't add anything else that does.
- **Self-contained.** Apple's frameworks only, with no third-party packages.
- **In the same style.** Take colours and text styles from `Theme.swift`, support Reduce Motion, and label controls for VoiceOver.
- **Tested.** Add a test when you change something in `ScurryCore`.
- **Focused.** One change per pull request.

**An easy first change:** if Back and Forward don't work in an app you use, add it to the list in [Navigation.swift](Sources/ScurryCore/Navigation.swift).

## Licence

Scurry is open source under the [MIT licence](LICENSE), and your contribution will be too. The Scurry name and icon and the author's photo [aren't included](NOTICE), so give your own version a different name and icon.
