# For the owner

**To approve someone**, click the link in their email. Their request opens on the Admin page. Choose how long the approval lasts, click **Approve and email**, and send the email that opens. The page appears only on a Mac that has your private key.

**To see who can use Scurry**, look under **People** on the Admin page. It shows everyone you've approved, but not when they last used it.

**To remove someone**, click **Remove** next to their name. Scurry signs a list of removed approvals and posts it to the `gh-pages` branch using GitHub's command line tool (`gh`), which must be signed in on your Mac. The list is public but holds only random IDs. **Allow again** undoes it.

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

Redraw the diagrams with `swift scripts/make-diagrams.swift`.

## Limits of approval

- A removal reaches Macs that are online within about an hour. A Mac that stays offline stops after 14 days.
- Versions before 1.3 don't check for removals.
- Expiry relies on the Mac's clock.
- Anyone with the source code can remove the check and build their own copy. The licence forbids it, but the app can't prevent it.
