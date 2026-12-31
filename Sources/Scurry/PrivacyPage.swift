import SwiftUI

struct PrivacyPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            PageHeader(title: "Privacy", subtitle: "What Scurry can use, and what the admin can see.")
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("What Scurry uses").font(.title3.bold())
                    fact("computermouse.fill", "Wheel and extra buttons", "To make them do what you choose.")
                    fact("macwindow", "Which app is in front", "To apply that app's settings.")
                    fact("rectangle.lefthalf.filled", "The front window's position", "Only at the moment you snap it.")
                    fact("keyboard", "Keys in the shortcut recorder", "Only while the recorder is open.")
                    fact("network", "The internet", "Only to send your approval request and collect the answer.")
                }.card().reveal(1)
                VStack(alignment: .leading, spacing: 16) {
                    Text("What the admin can see").font(.title3.bold())
                    fact("person.fill", "The name you typed", "You choose what to write.")
                    fact("number", "A code for this Mac", "It doesn't reveal your serial number.")
                    Divider()
                    Text("The admin can never see").font(.headline)
                    ForEach(["Your clicks, scrolling or typing", "Your screen, files or open apps", "Your settings, gestures or macros"], id: \.self) {
                        Label($0, systemImage: "eye.slash.fill")
                    }
                    Text("The admin also can't control your Mac.").foregroundStyle(Color.secondaryText)
                }.card().reveal(2)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Good to know").font(.headline)
                Text("macOS's Accessibility permission is broad: it would let an app do more than this. Scurry uses it only for the things listed here. It ignores your typing, left clicks and right clicks, and has no analytics.")
                Text("Requests are encrypted on your Mac, and only the admin's Mac can open them. The mailbox that passes them on sees scrambled data and, like any website, your internet address.")
            }.fixedSize(horizontal: false, vertical: true).card()
        }
    }
    private func fact(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold)).frame(width: 34, height: 34).background(Theme.accent, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .bold))
                Text(detail).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
        }.accessibilityElement(children: .combine)
    }
}
