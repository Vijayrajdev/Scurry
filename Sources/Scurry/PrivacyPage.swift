import ScurryCore
import SwiftUI

struct PrivacyPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            PageHeader(title: "Privacy", subtitle: "What Scurry can use, and what the admin can see.")
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("What Scurry uses").face(.title3.bold())
                    fact("computermouse.fill", "Wheel and extra buttons", "To make them do what you choose.")
                    fact("macwindow", "Which app is in front", "To apply that app's settings.")
                    fact("rectangle.lefthalf.filled", "The front window's position", "Only at the moment you snap it.")
                    fact("battery.75percent", "Bluetooth, if you allow it", "Only to read your connected mouse's battery.")
                    fact("keyboard", "Keys in the shortcut recorder", "Only while the recorder is open.")
                }.card().reveal(1)
                VStack(alignment: .leading, spacing: 16) {
                    Text("What the admin can see").face(.title3.bold())
                    fact("person.fill", "The name, email and message you send", "You choose what to write.")
                    fact("number", "A code for this Mac", "It doesn't reveal your serial number.")
                    Divider()
                    Text("The admin can never see").face(.headline)
                    ForEach(["Your clicks, scrolling or typing", "Your screen, files or open apps", "Your settings, gestures or macros"], id: \.self) {
                        Label($0, systemImage: "eye.slash.fill")
                    }
                    Text("The admin also can't control your Mac.").foregroundStyle(Color.secondaryText)
                }.card().reveal(2)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Good to know").face(.headline)
                Text("macOS's Accessibility permission is broad: it would let an app do more than this. Scurry uses it only for the things listed here. It ignores your typing, left clicks and right clicks, and has no analytics.")
                Text("Scurry connects to the internet for one thing: about once an hour, an approved Mac downloads a public list from GitHub to check that its approval hasn't been ended. It sends nothing about you or your Mac, though GitHub sees your internet address, as any website does. It keeps working offline for up to \(RemovalPolicy.offlineDays) days.")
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
