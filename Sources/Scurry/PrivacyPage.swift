import ScurryCore
import SwiftUI

struct PrivacyPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            PageHeader(title: L("Privacy"), subtitle: L("What Scurry can use, and what it never does."))
            Beside {
                VStack(alignment: .leading, spacing: 16) {
                    Text("What Scurry uses").face(.system(size: 15, weight: .semibold))
                    fact("computermouse.fill", L("Wheel and extra buttons"), L("To make them do what you choose. Scurry also sees if you're holding ⇧, ⌃, ⌥ or ⌘ as you use them."))
                    fact("macwindow", L("Which apps are in front and under the pointer"), L("To apply their settings. Scurry looks at where windows are, not what's in them."))
                    fact("square.stack.3d.up.fill", L("Which apps are open"), L("To spot another mouse app, and apps that scroll by themselves."))
                    fact("rectangle.lefthalf.filled", L("A window's position"), L("Only at the moment you snap it."))
                    fact("battery.75percent", L("Bluetooth, if you allow it"), L("Only to read the battery of your connected mouse and keyboard."))
                    fact("computermouse", L("A Logitech mouse, if you turn on its extras"), L("Scurry asks it about its buttons, DPI and thumb wheel, and gives everything back when you turn this off."))
                    fact("arrow.down.circle.fill", L("The internet, once a day"), L("To ask GitHub for the newest version number. GitHub sees your internet address, as any website does. You can turn this off on the General page. When you click Update, Scurry also downloads the new version from GitHub."))
                    fact("display", L("Your monitors"), L("Their names, settings and arrangement, to control them and put them back. This stays on your Mac."))
                    fact("keyboard", L("A few keys"), L("Your shortcuts, and nothing else you type: macOS tells Scurry only when one of them is pressed. The shortcut recorder and the key test see keys only while they're open. If you turn on monitor keys, Scurry also sees the brightness, volume and media keys."))
                    fact("hand.point.up.left.fill", L("Your trackpad, if you use its gestures"), L("Where your fingers touch, only while a gesture needs it. Nothing is kept."))
                    fact("doc.on.clipboard", L("The clipboard, if a snippet asks for it"), L("Only when you insert a snippet that contains {clipboard}."))
                    fact("link", L("Links from other apps, if you allow them"), L("So Shortcuts and other apps can press Scurry's switches. Links can't change your settings for good or run anything else."))
                    fact("arrow.left.arrow.right", L("Your keyboards"), L("Their names and models, to give macOS the key changes you chose. macOS makes the changes, so Scurry doesn't see the keys."))
                }.card().reveal(1)
                VStack(alignment: .leading, spacing: 16) {
                    Text("What Scurry never does").face(.system(size: 15, weight: .semibold))
                    fact("network.slash", L("Share anything about you"), L("Your settings and what you do are never sent anywhere."))
                    fact("eye.slash.fill", L("Watch you"), L("It doesn't record your typing, clicks or screen."))
                    fact("folder.fill", L("Read your files"), L("It keeps its settings on this Mac, and opens only files you choose."))
                    Divider()
                    Text("Feedback is up to you").face(.headline)
                    Text("The Support page opens an email in your mail app. Nothing is sent until you send it.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }.card().reveal(2)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Good to know").face(.headline)
                Text("macOS's Accessibility permission is broad: it would let an app do more than this. Scurry uses it only for the things listed here. It ignores your typing, left clicks and right clicks, and has no analytics.")
            }.fixedSize(horizontal: false, vertical: true).card()
        }
    }
    private func fact(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).face(.system(size: 15, weight: .medium)).sized(width: 24).padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).face(.system(size: 14, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                Text(detail).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
        }.accessibilityElement(children: .combine)
    }
}
