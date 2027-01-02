# For the owner

| Task | Command |
|---|---|
| Create the signing certificate (once) | `scripts/setup-signing.sh` |
| Build the app | `scripts/build-app.sh` |
| Build a zip for a release | `scripts/build-app.sh --zip` |
| Run the tests | `swift test` |
| Redraw the icon | `swift scripts/make-icon.swift Resources/AppIcon.icns site/icon.png` |
| Redraw the diagrams | `swift scripts/make-diagrams.swift` |

To have feedback emails addressed to you, put your email address in `~/.scurry-keys/contact.txt` before building. It's added to the app when you build it, and it's never in the source. Anyone who downloads the app can see it.

> [!IMPORTANT]
> Your signing certificate is in `~/.scurry-keys`, outside this repository. **Back that folder up and never share it.** If you lose the certificate, people will have to allow Scurry in Accessibility settings again after their next update.

## Releasing a new version

1. Change the version in `Resources/Info.plist`, and add it to `CHANGELOG.md`.
2. Run `scripts/build-app.sh --zip`. It also writes the version and SHA-256 into `Casks/scurry.rb`.
3. Commit, then publish `dist/Scurry.zip` as the release `v` plus the version. Scurry tells people about it within a day.
4. Copy `Casks/scurry.rb` to `Casks/` in the [homebrew-scurry](https://github.com/Vijayrajdev/homebrew-scurry) repository, so `brew upgrade` finds it.
5. On the product page, update the version, size and date beside the Download button, in `site/index.html` and on the `gh-pages` branch.

## Versions before 2.0

Scurry 1.x needed the owner's approval on each Mac. Versions 1.3 and 1.3.1 still check `removed.json` on the `gh-pages` branch, and stop after 14 days without it. **Keep that file** until nobody uses those versions.
