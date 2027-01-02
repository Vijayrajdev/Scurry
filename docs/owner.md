<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="header-owner-dark.svg"><img src="header-owner-light.svg" alt="For the owner" width="100%"></picture>
</p>

<p align="center">
  <a href="../README.md"><img src="https://img.shields.io/badge/Scurry-F000D8?style=flat-square" alt="Scurry"></a>
  <a href="../CHANGELOG.md"><img src="https://img.shields.io/badge/Changelog-35006F?style=flat-square" alt="Changelog"></a>
  <a href="roadmap.md"><img src="https://img.shields.io/badge/Roadmap-35006F?style=flat-square" alt="Roadmap"></a>
  <a href="tested.md"><img src="https://img.shields.io/badge/Tested%20with-35006F?style=flat-square" alt="Tested with"></a>
  <a href="../CONTRIBUTING.md"><img src="https://img.shields.io/badge/Contributing-35006F?style=flat-square" alt="Contributing"></a>
  <a href="../SECURITY.md"><img src="https://img.shields.io/badge/Security-35006F?style=flat-square" alt="Security"></a>
</p>

| Task | Command |
|---|---|
| Create the signing certificate (once) | `scripts/setup-signing.sh` |
| Build the app | `scripts/build-app.sh` |
| Build a zip for a release | `scripts/build-app.sh --zip` |
| Run the tests | `swift test` |
| Check the translations | `python3 scripts/strings.py` |
| Redraw the icon | `swift scripts/make-icon.swift Resources/AppIcon.icns site/icon.png` |
| Redraw the diagrams | `swift scripts/make-diagrams.swift` |

To have feedback emails addressed to you, put your email address in `~/.scurry-keys/contact.txt` before building. It's added to the app when you build it, and it's never in the source. Anyone who downloads the app can see it.

> [!IMPORTANT]
> Your signing certificate is in `~/.scurry-keys`, outside this repository. **Back that folder up and never share it.** If you lose the certificate, people will have to allow Scurry in Accessibility settings again after their next update.
>
> The same folder holds `updates.key`, which signs updates. If you lose it, nobody's **Update** button will work again, and everyone has to download the next version by hand. If someone else gets it, they could sign an update as you.

## Releasing a new version

1. Change both the version and the build number (`CFBundleVersion`, always higher) in `Resources/Info.plist`, and add the version to `CHANGELOG.md`.
2. Run `scripts/build-app.sh --zip`. It also writes the version and SHA-256 into `Casks/scurry.rb`, and the signed list for the **Update** button into `site/appcast.xml`. Don't change that file by hand, or its signature stops matching.
3. Commit, then publish `dist/Scurry.zip` as the release `v` plus the version. Scurry tells people about it within a day.
4. Copy `Casks/scurry.rb` to `Casks/` in the [homebrew-scurry](https://github.com/Vijayrajdev/homebrew-scurry) repository, so `brew upgrade` finds it.
5. Copy `site/appcast.xml` to the `gh-pages` branch, **after** the release is published. From then on the **Update** button installs the new version.
6. On the product page, update the version, size and date beside the Download button, in `site/index.html` and on the `gh-pages` branch.

## Versions before 2.0

Scurry 1.x needed the owner's approval on each Mac. Versions 1.3 and 1.3.1 still check `removed.json` on the `gh-pages` branch, and stop after 14 days without it. **Keep that file** until nobody uses those versions.
