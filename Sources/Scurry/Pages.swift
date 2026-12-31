import AppKit
import ScurryCore
import SwiftUI
import UniformTypeIdentifiers

struct HomePage: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page
    @Binding var selectedButton: Int
    @Environment(\.uiScale) private var scale

    var body: some View {
        PageStack(spacing: 28) {
            DepthsHero { n in selectedButton = n; go(.buttons) }
            HStack(alignment: .center, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(model.status.title, systemImage: model.status.symbol).face(.system(size: 24, weight: .bold))
                        .contentTransition(.symbolEffect(.replace))
                    Text(explanation).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                mainButton
            }.animation(.smooth, value: model.status)
            HStack(spacing: 0) {
                figure("\(model.config.defaultProfile.mappings.filter { ($0.button == 2 || model.config.hasSideButtons) && $0.action != .disabled }.count)", "gestures", .buttons)
                rule
                figure(scrollSettings.smooth ? "Smooth" : "Standard", scrollSettings.reverse ? "scrolling, reversed" : "scrolling", .scrolling)
                rule
                figure("\(model.config.appProfiles.count)", "apps with own settings", .apps)
            }
            HStack(spacing: 44 * scale.layout) {
                Toggle("Open Scurry at login", isOn: Binding(get: { model.launchesAtLogin }, set: model.setLaunchAtLogin))
                Toggle("Show icon in the menu bar", isOn: $model.showsMenuBarIcon)
                    .help("If you hide it, open Scurry again from Applications or Spotlight to get back here.")
            }.toggleStyle(TrailingSwitchStyle())
        }
    }

    private var rule: some View { Rectangle().fill(.white.opacity(0.22)).sized(width: 1, height: 74).padding(.trailing, 22) }
    private var scrollSettings: ScrollSettings { model.config.defaultProfile.scroll ?? ScrollSettings() }

    private func figure(_ value: String, _ label: String, _ target: Page) -> some View {
        Button { go(target) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(value).textCase(.uppercase).face(.poster(66)).lineLimit(1).sized(height: 58)
                HStack(spacing: 5) { Text(label); Image(systemName: "arrow.right").face(.caption.weight(.bold)).foregroundStyle(Theme.accent) }
                    .foregroundStyle(Color.secondaryText)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(TileButtonStyle())
    }

    private func go(_ p: Page) { withAnimation(.spring(duration: 0.4, bounce: 0.28)) { page = p } }

    @ViewBuilder private var mainButton: some View {
        switch model.status {
        case .needsApproval: Button("Get approved") { go(.approval) }.buttonStyle(PillButtonStyle(prominent: true))
        case .needsPermission: Button("Open Accessibility settings") { model.requestPermission() }.buttonStyle(PillButtonStyle(prominent: true))
        case .active, .paused:
            Button(model.isPaused ? "Resume" : "Pause", systemImage: model.isPaused ? "play.fill" : "pause.fill") {
                withAnimation(.smooth) { model.isPaused.toggle() }
            }.buttonStyle(PillButtonStyle(prominent: true))
        case .failed: EmptyView()
        }
    }

    private var explanation: String {
        switch model.status {
        case .active: "Your buttons, gestures and smooth scrolling are working."
        case .paused: "Your mouse is behaving as it would without Scurry."
        case .needsApproval: "This Mac needs a licence from the owner before Scurry can run."
        case .needsPermission: "macOS needs your permission before Scurry can change what your mouse does."
        case .failed: "Turn Scurry off and on again in System Settings, under Privacy & Security, Accessibility."
        }
    }
}

struct ScrollingPage: View {
    @EnvironmentObject var model: AppModel
    @Binding var profileID: UUID?
    @Namespace private var chosen

    var body: some View {
        let profile = model.profile(profileID)
        let isDefault = profile.wrappedValue.bundleID == nil
        let scroll = Binding(
            get: { profile.wrappedValue.scroll ?? model.config.defaultProfile.scroll ?? ScrollSettings() },
            set: { profile.wrappedValue.scroll = $0 })
        let current = ScrollPreset.matching(scroll.wrappedValue)
        PageStack {
            PageHeader(title: "Scrolling", subtitle: "Pick a feel. Your trackpad stays as it is.")
            ProfilePicker(profileID: $profileID)
            if !isDefault {
                Toggle("Use different scrolling in \(profile.wrappedValue.name)", isOn: Binding(
                    get: { profile.wrappedValue.scroll != nil },
                    set: { profile.wrappedValue.scroll = $0 ? scroll.wrappedValue : nil })).toggleStyle(TrailingSwitchStyle())
            }
            Group {
                HStack(spacing: 14) {
                    ForEach(ScrollPreset.allCases, id: \.self) { p in
                        ChoiceTile(title: p.title, detail: p.detail, symbol: p.symbol, isOn: current == p, namespace: chosen) {
                            scroll.wrappedValue = p.applied(to: scroll.wrappedValue)
                        }
                    }
                }.reveal(1)
                HStack(alignment: .top, spacing: 18) {
                    MotionCurve(settings: scroll.wrappedValue).card()
                    TryScrolling().sized(width: 250)
                }.reveal(2)
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text("Fine-tune").face(.title3.bold())
                        Spacer()
                        Text(current == nil ? "Custom" : current!.title).foregroundStyle(Color.secondaryText).contentTransition(.opacity)
                    }
                    Toggle(isOn: scroll.adaptive) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto adjust")
                            Text("Slow turns stay precise and quick flicks travel further.").face(.callout).foregroundStyle(Color.secondaryText)
                        }
                    }.disabled(!scroll.wrappedValue.smooth)
                    SliderRow(title: "Speed", low: "Slower", high: "Faster", value: scroll.speed, range: 0.25...4)
                    SliderRow(title: "Glide", low: "Short", high: "Long", value: scroll.smoothness, range: 0...1).disabled(!scroll.wrappedValue.smooth)
                    Toggle("Reverse the wheel direction", isOn: scroll.reverse)
                    Toggle(isOn: scroll.edgeBounce) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Stretch at the edges")
                            Text("Like a Magic Mouse: pages bounce at the top and bottom, and you can pull to refresh where an app supports it.").face(.callout).foregroundStyle(Color.secondaryText)
                        }
                    }.disabled(!scroll.wrappedValue.smooth)
                    Toggle("Smooth scrolling", isOn: scroll.smooth)
                }.toggleStyle(TrailingSwitchStyle()).card().reveal(3)
            }
            .disabled(!isDefault && profile.wrappedValue.scroll == nil)
            .animation(.smooth(duration: 0.3), value: scroll.wrappedValue)
        }
    }
}

extension ScrollPreset {
    var title: String {
        switch self {
        case .trackpad: "Trackpad"
        case .reading: "Reading"
        case .precise: "Precise"
        case .fast: "Fast"
        }
    }
    var detail: String {
        switch self {
        case .trackpad: "Natural glide"
        case .reading: "Slow and soft"
        case .precise: "Stops quickly"
        case .fast: "Long pages"
        }
    }
    var symbol: String {
        switch self {
        case .trackpad: "hand.draw.fill"
        case .reading: "book.fill"
        case .precise: "scope"
        case .fast: "hare.fill"
        }
    }
}

/// Something to scroll, so a change can be felt straight away.
struct TryScrolling: View {
    @Environment(\.uiScale) private var scale
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Scroll here to try it").face(.headline).sized(height: 44)
                ForEach(1..<61) { i in
                    HStack { Text("\(i)").face(.poster(26)); Spacer(); Capsule().fill(.white.opacity(0.35)).frame(width: CGFloat(40 + i * 37 % 90) * scale.layout, height: 6) }
                        .padding(.horizontal, 14).sized(height: 42)
                        .background(Theme.accent.opacity(0.18 + 0.5 * Double(i % 6) / 6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }.padding(12)
        }
        .sized(height: 226).background(.black.opacity(0.22)).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct AppsPage: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page
    @Binding var profileID: UUID?
    var body: some View {
        PageStack {
            PageHeader(title: "Apps", subtitle: "Give an app its own buttons or scrolling. Anything you don't change follows All apps.")
            Button("Add an app", systemImage: "plus", action: addApp).buttonStyle(PillButtonStyle(prominent: true))
            Group {
                VStack(spacing: 10) {
                    ForEach(model.config.appProfiles) { p in
                        HStack(spacing: 12) {
                            icon(p).resizable().sized(width: 34, height: 34).accessibilityHidden(true)
                            VStack(alignment: .leading) {
                                Text(p.name).face(.headline)
                                Text("\(p.mappings.count) button change\(p.mappings.count == 1 ? "" : "s")" + (p.scroll == nil ? "" : ", own scrolling"))
                                    .face(.caption).foregroundStyle(Color.secondaryText)
                            }
                            Spacer()
                            Button("Buttons") { profileID = p.id; withAnimation(.smooth) { page = .buttons } }
                            Button("Scrolling") { profileID = p.id; withAnimation(.smooth) { page = .scrolling } }
                            Button("Remove \(p.name)", systemImage: "trash") {
                                if profileID == p.id { profileID = nil }
                                withAnimation(.smooth) { model.config.appProfiles.removeAll { $0.id == p.id } }
                            }.labelStyle(.iconOnly)
                        }.card().reveal(1)
                    }
                }
            }
            if model.config.appProfiles.isEmpty { Text("No app settings yet.").foregroundStyle(Color.secondaryText) }
        }
    }

    private func icon(_ p: Profile) -> Image {
        if let id = p.bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
        }
        return Image(systemName: "app.dashed")
    }

    private func addApp() {
        guard let url = chooseApp() else { return }
        guard let id = Bundle(url: url)?.bundleIdentifier else { model.message = "That app has no identifier, so it can't have its own settings."; return }
        guard !model.config.appProfiles.contains(where: { $0.bundleID == id }) else { model.message = "That app is already in the list."; return }
        withAnimation(.smooth) { model.config.appProfiles.append(Profile(name: appName(url.path), bundleID: id)) }
    }
}

@MainActor func chooseApp() -> URL? {
    let panel = NSOpenPanel()
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowedContentTypes = [.application]
    return panel.runModal() == .OK ? panel.url : nil
}

struct ApprovalPage: View {
    @EnvironmentObject var model: AppModel
    @Local var name = NSFullUserName()
    @AppStorage("replyEmail") private var email = ""
    @Local var note = "Hi! Please approve my Mac for Scurry. Thank you."
    @Environment(\.openURL) private var openURL
    /// Hidden once approved, until the last month of a licence.
    private var canAsk: Bool {
        guard case .approved(let l) = model.approval else { return true }
        return l.expires.map { Double($0) - Date().timeIntervalSince1970 < 30 * 86_400 } ?? false
    }
    var body: some View {
        PageStack {
            PageHeader(title: "Approval", subtitle: "Scurry runs only on Macs the owner has approved.")
            HStack(spacing: 14) {
                switch model.approval {
                case .approved(let l):
                    Image(systemName: "checkmark.seal.fill").face(.system(size: 30))
                    VStack(alignment: .leading) {
                        Text("Approved for \(l.name)").face(.headline)
                        Text(l.expires.map { "Valid until \(Date(timeIntervalSince1970: TimeInterval($0)).formatted(date: .long, time: .omitted))" } ?? "Does not expire")
                            .foregroundStyle(Color.secondaryText)
                    }
                case .none:
                    Image(systemName: "seal").face(.system(size: 30))
                    Text("This Mac has no licence yet.").face(.headline)
                case .rejected(let e):
                    Image(systemName: "xmark.seal.fill").face(.system(size: 30)).foregroundStyle(.yellow)
                    Text(e.explanation).face(.headline)
                    if e == .needsCheck { Spacer(); Button(model.isChecking ? "Checking…" : "Check now", systemImage: "arrow.clockwise") { model.checkRemovals() }.buttonStyle(PillButtonStyle(prominent: true)).disabled(model.isChecking) }
                }
            }.card().reveal(1)
            if canAsk {
            VStack(alignment: .leading, spacing: 14) {
                Text("Ask the admin for approval").face(.title3.bold())
                HStack(spacing: 12) {
                    InputField(prompt: "Your name", text: $name, symbol: "person.fill")
                    InputField(prompt: "Your email, for the reply", text: $email, symbol: "envelope.fill")
                }
                NoteField(label: "Your message to the admin", text: $note, height: 84)
                HStack(spacing: 12) {
                    if let request = ApprovalRequest(name: name, device: model.deviceCode, email: email) {
                        let link = TextCode.link(request)
                        if let mail = Links.email(subject: "Scurry approval for \(request.name)", body: "\(note.prefix(2000))\n\nOpen this link on the Mac where you approve people:\n\(link)") {
                            Button("Email request", systemImage: "envelope.fill") { openURL(mail) }.buttonStyle(PillButtonStyle(prominent: true))
                        }
                        CopyButton(title: "Copy request", text: "\(note.prefix(2000))\n\n\(link)")
                    }
                }
                Text("Sends your name, your email if you add it, your message and a code for this Mac: \(model.deviceCode)").face(.caption).foregroundStyle(Color.secondaryText).textSelection(.enabled)
            }.card().reveal(2)
            }
            VStack(alignment: .leading, spacing: 14) {
                Text(canAsk ? "Got your approval?" : "Got a new approval?").face(.headline)
                Text("Click the link in the reply. If it doesn't open Scurry, copy the whole message and paste it here.").foregroundStyle(Color.secondaryText)
                HStack(spacing: 12) {
                    Button("Paste approval", systemImage: "doc.on.clipboard") {
                        model.importLicense(code: NSPasteboard.general.string(forType: .string) ?? "")
                    }.buttonStyle(PillButtonStyle())
                    Button("Choose licence file", systemImage: "folder") {
                        let panel = NSOpenPanel()
                        if let t = UTType(filenameExtension: "scurrylicense") { panel.allowedContentTypes = [t] }
                        if panel.runModal() == .OK, let url = panel.url { model.importLicense(from: url) }
                    }.buttonStyle(PillButtonStyle())
                }
            }.card().reveal(3)
        }
    }
}

struct AuthorPage: View {
    @Environment(\.uiScale) private var scale
    private static let photo = Bundle.main.url(forResource: "Author", withExtension: "jpg").flatMap(NSImage.init(contentsOf:))

    @ViewBuilder private var portrait: some View {
        if let photo = Self.photo { Image(nsImage: photo).resizable().scaledToFill() }
        else { Text("VR").face(.system(size: 38, weight: .heavy)) }
    }

    var body: some View {
        PageStack {
            HStack(alignment: .center, spacing: 36) {
                VStack(alignment: .leading, spacing: -34 * scale.layout) {
                    Text("VIJAY"); Text("RAJ")
                }
                .face(.poster(210)).lineLimit(1).minimumScaleFactor(0.5)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                CoinSpin {
                    portrait.sized(width: 270, height: 270).background(Theme.base).clipShape(Circle())
                        .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 5))
                }.accessibilityHidden(true)
            }
            .sized(height: 400)
            HStack {
                Text("Sr. Data Engineer and full-stack developer from Chennai").face(.title3)
                Spacer()
                Link(destination: Links.website) { Label("Website", systemImage: "globe") }.buttonStyle(PillButtonStyle(prominent: true))
                Link(destination: Links.linkedIn) { Label("LinkedIn", systemImage: "arrow.up.right") }.buttonStyle(PillButtonStyle())
                Link(destination: Links.github) { Label("GitHub", systemImage: "arrow.up.right") }.buttonStyle(PillButtonStyle())
            }

            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("About Scurry").face(.headline)
                    Text("Makes an ordinary mouse feel at home on a Mac. It ignores your typing and main clicks. See Privacy for everything it uses.").fixedSize(horizontal: false, vertical: true)
                    Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development")")
                        .foregroundStyle(Color.secondaryText)
                }.card().reveal(1)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Licence").face(.headline)
                    Text("Free to use on Macs the owner has approved. Please don't copy, change or share it without permission.")
                        .fixedSize(horizontal: false, vertical: true)
                    Text(Links.copyright).foregroundStyle(Color.secondaryText)
                }.card().reveal(2)
            }
        }
    }
}
