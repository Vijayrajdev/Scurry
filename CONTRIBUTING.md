<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/header-contribute-dark.svg"><img src="docs/header-contribute-light.svg" alt="Contributing" width="100%"></picture>
</p>

<p align="center">
  <a href="README.md"><img src="https://img.shields.io/badge/Scurry-F000D8?style=flat-square" alt="Scurry"></a>
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/Changelog-35006F?style=flat-square" alt="Changelog"></a>
  <a href="docs/roadmap.md"><img src="https://img.shields.io/badge/Roadmap-35006F?style=flat-square" alt="Roadmap"></a>
  <a href="docs/tested.md"><img src="https://img.shields.io/badge/Tested%20with-35006F?style=flat-square" alt="Tested with"></a>
  <a href="CONTRIBUTING.md"><img src="https://img.shields.io/badge/Contributing-35006F?style=flat-square" alt="Contributing"></a>
  <a href="SECURITY.md"><img src="https://img.shields.io/badge/Security-35006F?style=flat-square" alt="Security"></a>
</p>

<p align="center">
  <b>Thanks for wanting to help.</b><br>
  You don't need to write code: a clear bug report or a good idea is just as useful.
</p>

<p align="center">
  <a href="https://github.com/Vijayrajdev/Scurry/issues/new"><img src="https://img.shields.io/badge/Report%20a%20bug-F000D8?style=for-the-badge" alt="Report a bug"></a>
  <a href="https://github.com/Vijayrajdev/Scurry/issues"><img src="https://img.shields.io/badge/Open%20issues-35006F?style=for-the-badge" alt="Open issues"></a>
</p>

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/contributing-dark.svg"><img src="docs/contributing-light.svg" alt="A flowchart. If you found a bug or have an idea, open an issue. If you want to change the code, go ahead with a small fix, or agree on anything bigger in an issue first. Fork Scurry, make your change, run the tests until they pass and try it on your Mac. Then send a pull request. GitHub runs the tests and builds the app, and once the change is ready it becomes part of a coming release." width="100%"></picture>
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
| `Resources/*.lproj` | The translations |
| `Resources/Packs` | Ready-made buttons for apps |
| `site` | The product page and its pictures |
| `scripts` | Building the app and drawing the icon and diagrams |

## What makes a good change

- **Light.** Scurry should use almost no processor time when the mouse is still. Never do slow work in `InputEngine`, because it can delay the mouse.
- **Private.** No analytics. Scurry goes online only for updates, so please don't add anything else that does.
- **Self-contained.** Apple's frameworks, and Sparkle for updates. Please don't add other packages.
- **In the same style.** Take colours and text styles from `Theme.swift`, support Reduce Motion, and label controls for VoiceOver.
- **Tested.** Add a test when you change something in `ScurryCore`.
- **Focused.** One change per pull request.

## Easy first changes

- **Improve a translation.** Open `Resources/<language>.lproj/Localizable.strings`. The English is on the left and the translation on the right. Keep marks such as `%@` and `%1$lld`, because Scurry fills them in. Then run `python3 scripts/strings.py`, which tells you if something is missing or doesn't fit.
- **Add a language.** Copy one of those folders, rename it with the language's code and translate the right-hand side. Add the code to `TranslationTests.swift`.
- **Add ready-made buttons** for an app you know well. Copy a file in `Resources/Packs`, and use only shortcuts the app has by default.
- **Fix Back and Forward** in an app where they don't work, by adding it to the list in [Navigation.swift](Sources/ScurryCore/Navigation.swift).
- **Tell us what works.** Add your mouse, monitor or keyboard to [the tested list](docs/tested.md).

## Licence

Scurry is open source under the [MIT licence](LICENSE), and your contribution will be too. The Scurry name and icon and the author's photo [aren't included](NOTICE), so give your own version a different name and icon.
