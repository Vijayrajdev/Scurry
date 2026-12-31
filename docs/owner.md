# For the owner

**To approve someone**, open the Admin page, paste their request code, choose how long the approval lasts and click **Approve**. Then click **Email code** or **Copy approval code** to reply. The page appears only on a Mac that has your private key.

| Task | Command |
|---|---|
| First-time setup (keys and certificate) | `scripts/setup-owner.sh` |
| Build the app | `scripts/build-app.sh` |
| Build a zip to share | `scripts/build-app.sh --zip` |
| Try the approval steps with a separate, unapproved copy | `scripts/build-app.sh --test` |
| Approve someone for a year | `scripts/approve.sh "Name" DEVICE-CODE` |
| Approve someone for 30 days | `scripts/approve.sh "Name" DEVICE-CODE 30` |
| Run the tests | `swift test` |
| Redraw the banner | `swift scripts/make-banner.swift` |

To have request emails addressed to you, enter your email on the Admin page before building. It's stored in `~/.scurry-keys`, added to the app when you build it, and never in the source.

> [!IMPORTANT]
> Your keys are in `~/.scurry-keys`, outside this repository. **Back that folder up and never share it.** Anyone who has it can approve users, and if you lose it you must issue every licence again.

Redraw the README diagram with `swift scripts/make-architecture.swift`.

## Limits of approval

- A licence can't be withdrawn before it expires, so use short periods for people you are unsure about.
- Expiry relies on the Mac's clock.
- Anyone with the source code can remove the check and build their own copy. The licence forbids it, but the app can't prevent it.
