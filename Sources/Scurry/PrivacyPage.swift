import ScurryCore
import SwiftUI

struct PrivacyPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            PageHeader(title: "Privacy", subtitle: "What Scurry can use, and what it never does.")
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("What Scurry uses").face(.title3.bold())
                    fact("computermouse.fill", "Wheel and extra buttons", "To make them do what you choose. Scurry also sees if you're holding ⇧, ⌃, ⌥ or ⌘ as you use them.")
                    fact("macwindow", "Which apps are in front and under the pointer", "To apply their settings. Scurry looks at where windows are, not what's in them.")
                    fact("square.stack.3d.up.fill", "Which apps are open", "To spot another mouse app, and apps that scroll by themselves.")
                    fact("rectangle.lefthalf.filled", "A window's position", "Only at the moment you snap it.")
                    fact("battery.75percent", "Bluetooth, if you allow it", "Only to read your connected mouse's battery.")
                    fact("arrow.down.circle.fill", "The internet, once a day", "To ask GitHub for the newest version number. GitHub sees your internet address, as any website does. You can turn this off on the Support page.")
                    fact("keyboard", "Keys in the shortcut recorder", "Only while the recorder is open.")
                }.card().reveal(1)
                VStack(alignment: .leading, spacing: 16) {
                    Text("What Scurry never does").face(.title3.bold())
                    fact("network.slash", "Share anything about you", "Your settings and what you do are never sent anywhere.")
                    fact("eye.slash.fill", "Watch you", "It doesn't record your typing, clicks or screen.")
                    fact("folder.fill", "Read your files", "It keeps its settings on this Mac, and opens only files you choose.")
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
            Image(systemName: symbol).face(.system(size: 15, weight: .bold)).frame(width: 34, height: 34).background(Theme.accent, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).face(.system(size: 14, weight: .bold))
                Text(detail).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
        }.accessibilityElement(children: .combine)
    }
}
