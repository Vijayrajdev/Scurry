import AppKit
import ScurryCore
import SwiftUI
import UniformTypeIdentifiers

struct HomePage: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page
    @Binding var selectedButton: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 20) {
                VStack(alignment: .leading, spacing: 14) {
                    Label(model.status == .active ? "Active" : "Not running", systemImage: "circle.fill")
                        .font(.caption.weight(.bold)).foregroundStyle(model.status == .active ? Theme.accent : .white)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(.white.opacity(0.10), in: Capsule())
                    Text(model.status.title).font(.system(size: 38, weight: .heavy, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(explanation).font(.title3).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                    mainButton
                }
                Spacer(minLength: 0)
                MouseArt(selected: nil) { n in selectedButton = n; go(.buttons) }.padding(.trailing, 14)
            }.card().animation(.smooth, value: model.status)

            Group {
                HStack(spacing: 14) {
                    tile("Buttons", "\(model.config.defaultProfile.mappings.count) gestures", "computermouse.fill", .buttons)
                    tile("Scrolling", scrollSummary, "scroll.fill", .scrolling)
                    tile("Apps", model.config.appProfiles.isEmpty ? "None yet" : "\(model.config.appProfiles.count) with own settings", "square.grid.2x2.fill", .apps)
                }
            }

            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Private by design").font(.headline)
                    Label("Never sees typing, left clicks or right clicks", systemImage: "keyboard")
                    Label("Never connects to the internet", systemImage: "wifi.slash")
                    Label("Settings stay in a private file on this Mac", systemImage: "lock.fill")
                }.card()
                Toggle(isOn: Binding(get: { model.launchesAtLogin }, set: model.setLaunchAtLogin)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Open at login").font(.headline)
                        Text("Starts quietly in the menu bar").foregroundStyle(Color.secondaryText)
                    }
                }.toggleStyle(TrailingSwitchStyle()).card().frame(width: 270)
            }
        }
    }

    private func go(_ p: Page) { withAnimation(.spring(duration: 0.4, bounce: 0.28)) { page = p } }

    private func tile(_ title: String, _ value: String, _ symbol: String, _ target: Page) -> some View {
        Button { go(target) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.accent).frame(height: 24)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.caption.weight(.bold)).foregroundStyle(Color.secondaryText)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(value).foregroundStyle(Color.secondaryText).lineLimit(1)
                }
            }.card()
        }.buttonStyle(TileButtonStyle())
    }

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

    private var scrollSummary: String {
        let s = model.config.defaultProfile.scroll ?? ScrollSettings()
        return (s.smooth ? "Smooth" : "Standard") + (s.reverse ? ", reversed" : "")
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
    var body: some View {
        let profile = model.profile(profileID)
        let isDefault = profile.wrappedValue.bundleID == nil
        let scroll = Binding(
            get: { profile.wrappedValue.scroll ?? model.config.defaultProfile.scroll ?? ScrollSettings() },
            set: { profile.wrappedValue.scroll = $0 })
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Scrolling", subtitle: "Applies to mouse wheels only. Your trackpad stays as it is.")
            MotionCurve(settings: scroll.wrappedValue)
            ProfilePicker(profileID: $profileID)
            if !isDefault {
                Toggle("Use different scrolling in \(profile.wrappedValue.name)", isOn: Binding(
                    get: { profile.wrappedValue.scroll != nil },
                    set: { profile.wrappedValue.scroll = $0 ? scroll.wrappedValue : nil })).toggleStyle(TrailingSwitchStyle()).card()
            }
            VStack(alignment: .leading, spacing: 16) {
                Toggle("Smooth scrolling", isOn: scroll.smooth)
                if scroll.wrappedValue.smooth {
                    SliderRow(title: "Feel", low: "Snappy", high: "Floaty", value: scroll.smoothness, range: 0...1).transition(.opacity)
                }
                SliderRow(title: "Speed", low: "Slower", high: "Faster", value: scroll.speed, range: 0.25...4)
                Toggle("Reverse the wheel direction", isOn: scroll.reverse)
            }
            .toggleStyle(TrailingSwitchStyle()).card()
            .disabled(!isDefault && profile.wrappedValue.scroll == nil)
            .animation(.smooth(duration: 0.25), value: scroll.wrappedValue.smooth)
        }
    }
}

struct AppsPage: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page
    @Binding var profileID: UUID?
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Apps", subtitle: "Give an app its own buttons or scrolling. Anything you don't change follows All apps.")
            Button("Add an app", systemImage: "plus", action: addApp).buttonStyle(PillButtonStyle(prominent: true))
            Group {
                VStack(spacing: 10) {
                    ForEach(model.config.appProfiles) { p in
                        HStack(spacing: 12) {
                            icon(p).resizable().frame(width: 34, height: 34).accessibilityHidden(true)
                            VStack(alignment: .leading) {
                                Text(p.name).font(.headline)
                                Text("\(p.mappings.count) button change\(p.mappings.count == 1 ? "" : "s")" + (p.scroll == nil ? "" : ", own scrolling"))
                                    .font(.caption).foregroundStyle(Color.secondaryText)
                            }
                            Spacer()
                            Button("Buttons") { profileID = p.id; withAnimation(.smooth) { page = .buttons } }
                            Button("Scrolling") { profileID = p.id; withAnimation(.smooth) { page = .scrolling } }
                            Button("Remove \(p.name)", systemImage: "trash") {
                                if profileID == p.id { profileID = nil }
                                withAnimation(.smooth) { model.config.appProfiles.removeAll { $0.id == p.id } }
                            }.labelStyle(.iconOnly)
                        }.card()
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
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Approval", subtitle: "Scurry runs only on Macs the owner has approved.")
            HStack(spacing: 14) {
                switch model.approval {
                case .approved(let l):
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 30))
                    VStack(alignment: .leading) {
                        Text("Approved for \(l.name)").font(.headline)
                        Text(l.expires.map { "Valid until \(Date(timeIntervalSince1970: TimeInterval($0)).formatted(date: .long, time: .omitted))" } ?? "Does not expire")
                            .foregroundStyle(Color.secondaryText)
                    }
                case .none:
                    Image(systemName: "seal").font(.system(size: 30))
                    Text("This Mac has no licence yet.").font(.headline)
                case .rejected(let e):
                    Image(systemName: "xmark.seal.fill").font(.system(size: 30)).foregroundStyle(.yellow)
                    Text(e.explanation).font(.headline)
                }
            }.card()
            VStack(alignment: .leading, spacing: 12) {
                Text("1. Send a request to the owner").font(.headline)
                HStack {
                    TextField("Your name", text: $name).textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                    if let request = ApprovalRequest(name: name, device: model.deviceCode) {
                        CopyButton(title: "Copy request", text: TextCode.encode(request))
                        ShareLink(item: TextCode.encode(request)) { Label("Share", systemImage: "square.and.arrow.up") }.buttonStyle(PillButtonStyle())
                    }
                }
                Text("The request holds this name and a code for this Mac: \(model.deviceCode). It does not reveal your serial number.")
                    .font(.caption).foregroundStyle(Color.secondaryText).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }.card()
            VStack(alignment: .leading, spacing: 12) {
                Text("2. Add the approval you get back").font(.headline)
                HStack {
                    Button("Paste approval code", systemImage: "doc.on.clipboard") {
                        model.importLicense(code: NSPasteboard.general.string(forType: .string) ?? "")
                    }.buttonStyle(PillButtonStyle(prominent: true))
                    Button("Choose licence file", systemImage: "folder") {
                        let panel = NSOpenPanel()
                        if let t = UTType(filenameExtension: "scurrylicense") { panel.allowedContentTypes = [t] }
                        if panel.runModal() == .OK, let url = panel.url { model.importLicense(from: url) }
                    }.buttonStyle(PillButtonStyle())
                }
            }.card()
        }
    }
}

struct AuthorPage: View {
    @Local var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let photo = Bundle.main.url(forResource: "Author", withExtension: "jpg").flatMap(NSImage.init(contentsOf:))

    @ViewBuilder private var portrait: some View {
        if let photo = Self.photo { Image(nsImage: photo).resizable().scaledToFill() }
        else { Text("VR").font(.system(size: 38, weight: .heavy, design: .rounded)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 0) {
                LinearGradient(colors: [Theme.base, Theme.accent], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 130)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "computermouse.fill").font(.system(size: 150)).foregroundStyle(.white.opacity(0.16))
                            .rotationEffect(.degrees(18)).offset(x: -24, y: -6)
                    }.clipped()
                VStack(spacing: 10) {
                    CoinSpin {
                        portrait.frame(width: 124, height: 124).background(Theme.base).clipShape(Circle())
                        .overlay(Circle().strokeBorder(AngularGradient(colors: [Theme.accent, Theme.surface, Theme.accent], center: .center), lineWidth: 4))
                    }
                        .scaleEffect(appeared || reduceMotion ? 1 : 0.5)
                        .padding(.top, -62).accessibilityHidden(true)
                    Text("Vijay Raj").font(.system(size: 36, weight: .heavy, design: .rounded))
                    Text("Sr. Data Engineer and full-stack developer from Chennai").font(.title3).foregroundStyle(Color.secondaryText)
                    HStack {
                        Link(destination: Links.linkedIn) { Label("LinkedIn", systemImage: "arrow.up.right") }.buttonStyle(PillButtonStyle(prominent: true))
                        Link(destination: Links.github) { Label("GitHub", systemImage: "arrow.up.right") }.buttonStyle(PillButtonStyle())
                    }.padding(.top, 6)
                }.padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .onAppear { withAnimation(.spring(duration: 0.7, bounce: 0.4)) { appeared = true } }

            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("About Scurry").font(.headline)
                    Text("A small, private app that makes an ordinary mouse feel at home on a Mac.").fixedSize(horizontal: false, vertical: true)
                    Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development")")
                        .foregroundStyle(Color.secondaryText)
                }.card()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Thanks").font(.headline)
                    Text("Inspired by Mac Mouse Fix by Noah Nuebling. Scurry is a separate app, written from scratch, and is not affiliated with it.")
                        .fixedSize(horizontal: false, vertical: true)
                    Link("See Mac Mouse Fix", destination: URL(string: "https://macmousefix.com")!).foregroundStyle(.white).underline()
                }.card()
            }
        }
    }
}
