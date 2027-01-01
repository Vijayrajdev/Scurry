import AppKit
import ScurryCore
import SwiftUI

struct HomePage: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page
    @Binding var selectedButton: Int
    @Environment(\.uiScale) private var scale

    var body: some View {
        PageStack(spacing: 28) {
            DepthsHero { n in selectedButton = n; go(.buttons) }
            Beside(alignment: .center, spacing: scale.isCompact ? 14 : 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(model.status.title, systemImage: model.status.symbol).face(.system(size: 24, weight: .bold))
                        .contentTransition(.symbolEffect(.replace))
                    Text(explanation).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                mainButton
            }.animation(.smooth, value: model.status)
            UpdateCard(updates: model.updates)
            if !model.otherMouseApps.isEmpty {
                let names = model.otherMouseApps.formatted(.list(type: .and))
                HStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill").face(.system(size: 20, weight: .bold)).foregroundStyle(.yellow).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(names) \(model.otherMouseApps.count == 1 ? "is" : "are") running too").face(.headline)
                        Text("Two apps changing the same mouse can make scrolling jumpy and buttons act twice. Quit one, or turn off what they share.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                    }
                }.card()
            }
            HStack(spacing: 0) {
                figure("\(model.config.defaultProfile.mappings.filter { ($0.button == 2 || model.config.hasSideButtons) && $0.action != .disabled }.count)", "gestures", .buttons)
                rule
                figure(scrollSettings.smooth ? "Smooth" : "Standard", scrollSettings.reverse ? "scrolling, reversed" : "scrolling", .scrolling)
                rule
                figure("\(model.config.appProfiles.count)", "apps with own settings", .apps)
            }
            Beside(alignment: .center, spacing: scale.isCompact ? 14 : 36 * scale.layout) {
                Toggle("Open Scurry at login", isOn: Binding(get: { model.launchesAtLogin }, set: model.setLaunchAtLogin))
                Toggle("Show icon in the menu bar", isOn: $model.showsMenuBarIcon)
                    .help("If you hide it, open Scurry again from Applications or Spotlight to get back here.")
                HStack {
                    Text("Text size").accessibilityHidden(true)
                    Spacer(minLength: 12)
                    Picker("Text size", selection: $model.textSize) { ForEach(TextSize.allCases, id: \.self) { Text($0.title).tag($0) } }
                        .labelsHidden().fixedSize().help("Makes the words and controls in Scurry's own windows larger.")
                }
            }.toggleStyle(TrailingSwitchStyle())
        }
    }

    private var rule: some View { Rectangle().fill(.white.opacity(0.22)).sized(width: 1, height: 74).padding(.trailing, 22) }
    private var scrollSettings: ScrollSettings { model.config.defaultProfile.scroll ?? ScrollSettings() }

    private func figure(_ value: String, _ label: String, _ target: Page) -> some View {
        Button { go(target) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(value).textCase(.uppercase).face(.poster(66)).lineLimit(1).minimumScaleFactor(0.5).sized(height: 58)
                HStack(spacing: 5) { Text(label); Image(systemName: "arrow.right").face(.caption.weight(.bold)).accessibilityHidden(true) }
                    .foregroundStyle(Color.secondaryText)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(TileButtonStyle())
    }

    private func go(_ p: Page) { withAnimation(.spring(duration: 0.4, bounce: 0.28)) { page = p } }

    @ViewBuilder private var mainButton: some View {
        switch model.status {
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
        case .needsPermission: "macOS needs your permission before Scurry can change what your mouse does."
        case .failed: "Turn Scurry off and on again in System Settings, under Privacy & Security, Accessibility."
        }
    }
}

struct ScrollingPage: View {
    @EnvironmentObject var model: AppModel
    @Binding var profileID: UUID?
    @Namespace private var chosen
    @Local var findsFeel = false
    @Environment(\.uiScale) private var scale

    var body: some View {
        let profile = model.profile(profileID)
        let p = profile.wrappedValue, isDefault = p.isBase
        let selfScrolls = p.bundleID.map { model.selfScrolling[$0] != nil } ?? false
        let inherited = model.config.chain(app: p.bundleID, mouse: p.mouse).compactMap(\.scroll).last ?? ScrollSettings()
        let scroll = Binding(
            get: { profile.wrappedValue.scroll ?? inherited },
            set: { profile.wrappedValue.scroll = $0 })
        let current = ScrollPreset.matching(scroll.wrappedValue)
        PageStack {
            PageHeader(title: "Scrolling", subtitle: model.scope(p, app: "is under the pointer") ?? "Pick a feel. Your trackpad stays as it is.")
            ProfilePicker(profileID: $profileID)
            if !isDefault {
                Toggle("Use different scrolling here", isOn: Binding(
                    get: { profile.wrappedValue.scroll != nil },
                    set: { profile.wrappedValue.scroll = $0 ? scroll.wrappedValue : nil })).toggleStyle(TrailingSwitchStyle())
                if selfScrolls, p.scroll == nil { Text("\(p.name) scrolls smoothly by itself, so Scurry leaves that to it. Turn this on to use Scurry's instead.").foregroundStyle(Color.secondaryText) }
            }
            Group {
                ChoiceGrid(items: ScrollPreset.allCases) { p in
                    ChoiceTile(title: p.title, detail: p.detail, symbol: p.symbol, isOn: current == p, namespace: chosen) {
                        scroll.wrappedValue = p.applied(to: scroll.wrappedValue)
                    }
                }.reveal(1)
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Not sure which?").face(.headline)
                        Text("Compare two samples at a time, and Scurry works out the settings.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button("Find your feel", systemImage: "hand.point.up.left.and.text.fill") { findsFeel = true }.buttonStyle(PillButtonStyle(prominent: true))
                }.reveal(2)
                Beside {
                    MotionCurve(settings: scroll.wrappedValue).card()
                    TryScrolling().sized(width: scale.isCompact ? nil : 250)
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
                    SliderRow(title: "Speed", low: "Slower", high: "Faster", value: scroll.speed, range: 0.25...4, spoken: timesSpoken)
                    SliderRow(title: "Glide", low: "Short", high: "Long", value: scroll.smoothness, range: 0...1).disabled(!scroll.wrappedValue.smooth)
                    Toggle("Reverse the wheel direction", isOn: scroll.reverse)
                    option("Separate settings for sideways scrolling", "For a wheel that tilts, or scrolling with \((model.config.wheelKeys ?? WheelKeys())[.sideways]?.symbol ?? "a key") held.", scroll.hasOwnSideways)
                    if let side = Binding(scroll.sideways) {
                        VStack(alignment: .leading, spacing: 18) {
                            SliderRow(title: "Sideways speed", low: "Slower", high: "Faster", value: side.speed, range: 0.25...4, spoken: timesSpoken)
                            SliderRow(title: "Sideways glide", low: "Short", high: "Long", value: side.smoothness, range: 0...1).disabled(!scroll.wrappedValue.smooth)
                            Toggle("Reverse sideways scrolling", isOn: side.reverse)
                        }.padding(.leading, 22).transition(.opacity)
                    }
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
            if isDefault { WheelKeysCard().reveal(4) }
        }
        .sheet(isPresented: $findsFeel) { FeelSheet(start: scroll.wrappedValue) { scroll.wrappedValue = $0 } }
    }
}

func timesSpoken(_ v: Double) -> String { "\(v.formatted(.number.precision(.fractionLength(0...2)))) times" }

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
    var title = "Scroll here to try it", height: CGFloat = 226
    @Environment(\.uiScale) private var scale
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(title).face(.headline).sized(height: 44)
                ForEach(1..<61) { i in
                    HStack { Text("\(i)").face(.poster(26)); Spacer(); Capsule().fill(.white.opacity(0.35)).frame(width: CGFloat(40 + i * 37 % 90) * scale.layout, height: 6) }
                        .padding(.horizontal, 14).sized(height: 42)
                        .background(Theme.accent.opacity(0.18 + 0.5 * Double(i % 6) / 6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }.padding(12)
        }
        .sized(height: height).background(.black.opacity(0.22)).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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
                        Beside(alignment: .center, spacing: 12) {
                            HStack(spacing: 12) {
                            icon(p).resizable().sized(width: 34, height: 34).accessibilityHidden(true)
                            VStack(alignment: .leading) {
                                Text(p.name).face(.headline)
                                Text(p.isOff ? "Scurry is off here" : "\(p.mappings.count) button change\(p.mappings.count == 1 ? "" : "s")" + (p.scroll == nil ? "" : ", own scrolling"))
                                    .face(.callout).foregroundStyle(Color.secondaryText)
                            }
                            Spacer(minLength: 0)
                            }
                            HStack(spacing: 12) {
                            Toggle("Turn Scurry off in this app", isOn: Binding(get: { p.isOff }, set: { model.profile(p.id).wrappedValue.isOff = $0 }))
                                .toggleStyle(.switch).controlSize(.small).accessibilityLabel("Turn Scurry off in \(p.name)")
                            Group {
                                Button("Buttons") { profileID = p.id; withAnimation(.smooth) { page = .buttons } }
                                Button("Scrolling") { profileID = p.id; withAnimation(.smooth) { page = .scrolling } }
                            }.disabled(p.isOff)
                            Button("Remove \(p.name)", systemImage: "trash") {
                                if profileID == p.id { profileID = nil }
                                withAnimation(.smooth) { if let id = p.bundleID { model.config.removeApp(id) } }
                            }.labelStyle(.iconOnly)
                            }
                        }.card().reveal(1)
                    }
                }
            }
            if model.config.appProfiles.isEmpty { Text("No app settings yet.").foregroundStyle(Color.secondaryText) }
            VStack(alignment: .leading, spacing: 12) {
                Text("Apps that scroll by themselves").face(.title3.bold())
                Text("Remote desktops, virtual machines and games have their own scrolling, so Scurry doesn't smooth it a second time. Everything else still works there.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                let apps = model.selfScrolling.filter { id, _ in !model.config.appProfiles.contains { $0.bundleID == id && $0.scroll != nil } }.sorted { $0.value < $1.value }
                if apps.isEmpty { Text("None are open now.") }
                ForEach(apps, id: \.key) { id, name in
                    HStack { Text(name).face(.headline); Spacer(); Button("Smooth it anyway") { smooth(id, name) }.buttonStyle(PillButtonStyle()) }
                }
            }.card().reveal(2)
        }
    }

    private func icon(_ p: Profile) -> Image {
        if let id = p.bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
        }
        return Image(systemName: "app.dashed")
    }

    private func smooth(_ id: String, _ name: String) {
        withAnimation(.smooth) {
            let scroll = model.config.defaultProfile.scroll ?? ScrollSettings()
            if let i = model.config.appProfiles.firstIndex(where: { $0.bundleID == id }) { model.config.appProfiles[i].scroll = scroll }
            else { model.config.appProfiles.append(Profile(name: name, bundleID: id, scroll: scroll)) }
        }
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

@MainActor func chooseFile() -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    return panel.runModal() == .OK ? panel.url : nil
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
                VStack(alignment: .leading, spacing: (scale.isCompact ? -24 : -34) * scale.layout) {
                    Text("VIJAY"); Text("RAJ")
                }
                .face(.poster(scale.isCompact ? 150 : 210)).lineLimit(1).minimumScaleFactor(0.5)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                CoinSpin {
                    portrait.sized(width: scale.isCompact ? 210 : 270, height: scale.isCompact ? 210 : 270).background(Theme.base).clipShape(Circle())
                        .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 5))
                }.accessibilityHidden(true)
            }
            .sized(height: scale.isCompact ? 300 : 400)
            Beside(alignment: .center, spacing: 12) {
                Text("Sr. Data Engineer and full-stack developer from Chennai").face(.title3)
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                Link(destination: Links.website) { Label("Website", systemImage: "globe") }.buttonStyle(PillButtonStyle(prominent: true))
                Link(destination: Links.linkedIn) { Label("LinkedIn", systemImage: "arrow.up.right") }.buttonStyle(PillButtonStyle())
                Link(destination: Links.github) { Label("GitHub", systemImage: "arrow.up.right") }.buttonStyle(PillButtonStyle())
                }
            }

            Beside(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("About Scurry").face(.headline)
                    Text("Makes an ordinary mouse feel at home on a Mac. It ignores your typing and main clicks. See Privacy for everything it uses.").fixedSize(horizontal: false, vertical: true)
                    Text("Version \(UpdateChecker.current)")
                        .foregroundStyle(Color.secondaryText)
                }.card().reveal(1)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Licence").face(.headline)
                    Text("Free and open source, under the MIT licence. You can use, change and share it.")
                        .fixedSize(horizontal: false, vertical: true)
                    Text(Links.copyright).foregroundStyle(Color.secondaryText)
                }.card().reveal(2)
            }
        }
    }
}
