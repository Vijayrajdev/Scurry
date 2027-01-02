import AppKit
import ScurryCore
import SwiftUI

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
            PageHeader(title: L("Scrolling"), subtitle: model.scope(p, underPointer: true) ?? L("Pick a feel. Your trackpad stays as it is."))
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
                        Text("Fine-tune").face(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text(current == nil ? L("Custom") : current!.title).foregroundStyle(Color.secondaryText).contentTransition(.opacity)
                    }
                    Toggle(isOn: scroll.adaptive) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto adjust")
                            Text("Slow turns stay precise and quick flicks travel further.").face(.callout).foregroundStyle(Color.secondaryText)
                        }
                    }.disabled(!scroll.wrappedValue.smooth)
                    SliderRow(title: L("Speed"), low: L("Slower"), high: L("Faster"), value: scroll.speed, range: 0.25...4, spoken: timesSpoken)
                    SliderRow(title: L("Glide"), low: L("Short"), high: L("Long"), value: scroll.smoothness, range: 0...1).disabled(!scroll.wrappedValue.smooth)
                    Toggle("Reverse the wheel direction", isOn: scroll.reverse)
                    option(L("Separate settings for sideways scrolling"), L("For a wheel that tilts, or scrolling with \((model.config.wheelKeys ?? WheelKeys())[.sideways]?.symbol ?? L("a key")) held."), scroll.hasOwnSideways)
                    if let side = Binding(scroll.sideways) {
                        VStack(alignment: .leading, spacing: 18) {
                            SliderRow(title: L("Sideways speed"), low: L("Slower"), high: L("Faster"), value: side.speed, range: 0.25...4, spoken: timesSpoken)
                            SliderRow(title: L("Sideways glide"), low: L("Short"), high: L("Long"), value: side.smoothness, range: 0...1).disabled(!scroll.wrappedValue.smooth)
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

func timesSpoken(_ v: Double) -> String { L("\(v.formatted(.number.precision(.fractionLength(0...2)))) times") }

extension ScrollPreset {
    var title: String {
        switch self {
        case .trackpad: L("Trackpad")
        case .reading: L("Reading")
        case .precise: L("Precise")
        case .fast: L("Fast")
        }
    }
    var detail: String {
        switch self {
        case .trackpad: L("Natural glide")
        case .reading: L("Slow and soft")
        case .precise: L("Stops quickly")
        case .fast: L("Long pages")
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
    var title = L("Scroll here to try it"), height: CGFloat = 226
    @Environment(\.uiScale) private var scale
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(title).face(.headline).sized(height: 44)
                ForEach(1..<61) { i in
                    HStack { Text("\(i)").face(.system(size: 17, weight: .semibold)).monospacedDigit(); Spacer(); Capsule().fill(.ink.opacity(0.35)).frame(width: CGFloat(40 + i * 37 % 90) * scale.layout, height: 6) }
                        .padding(.horizontal, 14).sized(height: 42)
                        .background(Theme.accent.opacity(0.18 + 0.5 * Double(i % 6) / 6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }.padding(12)
        }.scrollIndicators(ScrollBars.visibility)
        .sized(height: height).background(Theme.well).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct AppsPage: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page
    @Binding var profileID: UUID?
    private func offSwitch(_ p: Profile) -> some View {
        Toggle("Turn Scurry off in this app", isOn: Binding(get: { p.isOff }, set: { model.profile(p.id).wrappedValue.isOff = $0 }))
            .toggleStyle(.switch).controlSize(.small).accessibilityLabel("Turn Scurry off in \(p.name)")
    }
    @ViewBuilder private func choices(_ p: Profile) -> some View {
        if !model.displays.monitors.isEmpty || p.brightness != nil {
            Picker("Monitor brightness in \(p.name)", selection: Binding(get: { p.brightness }, set: { v in if let i = model.config.appProfiles.firstIndex(where: { $0.id == p.id }) { model.config.appProfiles[i].brightness = v } })) {
                Text("Usual brightness").tag(Double?.none)
                ForEach([0.1, 0.25, 0.4, 0.5, 0.6, 0.75, 0.9, 1], id: \.self) { Text("Brightness \($0.formatted(.percent.precision(.fractionLength(0))))").tag(Double?.some($0)) }
                if let b = p.brightness, ![0.1, 0.25, 0.4, 0.5, 0.6, 0.75, 0.9, 1].contains(b) { Text("Brightness \(b.formatted(.percent.precision(.fractionLength(0))))").tag(Double?.some(b)) }
            }.labelsHidden().fixedSize().quiet().help("How bright your monitors are while \(p.name) is in front")
        }
        Group {
            Button("Buttons") { profileID = p.id; withAnimation(.smooth) { page = .buttons } }
            Button("Scrolling") { profileID = p.id; withAnimation(.smooth) { page = .scrolling } }
        }.quiet().disabled(p.isOff)
        Button("Remove \(p.name)", systemImage: "trash") {
            if profileID == p.id { profileID = nil }
            withAnimation(.smooth) { if let id = p.bundleID { model.config.removeApp(id) } }
        }.labelStyle(.iconOnly).quiet()
    }
    var body: some View {
        PageStack {
            PageHeader(title: L("Apps"), subtitle: L("Give an app its own buttons or scrolling. Anything you don't change follows All apps."))
            Button("Add an app", systemImage: "plus", action: addApp).buttonStyle(PillButtonStyle(prominent: true))
            if !model.config.appProfiles.isEmpty {
                VStack(spacing: 14) {
                    ForEach(model.config.appProfiles) { p in
                        if p.id != model.config.appProfiles.first?.id { Divider() }
                        Beside(alignment: .center, spacing: 12) {
                            HStack(spacing: 12) {
                            icon(p).resizable().sized(width: 34, height: 34).accessibilityHidden(true)
                            VStack(alignment: .leading) {
                                Text(p.name).face(.headline)
                                Text(p.isOff ? L("Scurry is off here") : p.scroll == nil ? L("Changed button actions: \(p.mappings.count)") : L("Changed button actions: \(p.mappings.count), and its own scrolling"))
                                    .face(.callout).foregroundStyle(Color.secondaryText)
                            }
                            Spacer(minLength: 0)
                            }
                            // One line if it fits, otherwise the switch goes above.
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 12) { offSwitch(p).fixedSize(); choices(p) }
                                VStack(alignment: .leading, spacing: 10) { offSwitch(p); HStack(spacing: 12) { choices(p) } }
                            }.layoutPriority(1)
                        }
                    }
                }.card()
            }
            if model.config.appProfiles.isEmpty { Text("No app settings yet.").foregroundStyle(Color.secondaryText) }
            PacksCard()
            VStack(alignment: .leading, spacing: 12) {
                Text("Apps that scroll by themselves").face(.system(size: 15, weight: .semibold))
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
        guard let id = Bundle(url: url)?.bundleIdentifier else { model.message = L("That app has no identifier, so it can't have its own settings."); return }
        guard !model.config.appProfiles.contains(where: { $0.bundleID == id }) else { model.message = L("That app is already in the list."); return }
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
    private static var photo: NSImage? { Bundle.main.url(forResource: "Author", withExtension: "jpg").map { url in DeskModel.once("photo") { NSImage(contentsOf: url) ?? NSImage() } } }

    var body: some View {
        GeometryReader { g in
            let k = scale.layout, side = (scale.isCompact ? 28 : 40) * k, whole = min(g.size.width, 940 * k), left = (g.size.width - whole) / 2 + side
            let words = (whole - 2 * side) * (scale.isCompact ? 0.54 : 0.5), hanging = whole - 2 * side - words
            ZStack(alignment: .leading) {
                BadgeScene(photo: Self.photo, middle: left + words + hanging / 2 + 14 * k, width: hanging - 20 * k).ignoresSafeArea()
                VStack(alignment: .leading, spacing: 20 * k) {
                    VStack(alignment: .leading, spacing: 10 * k) {
                        Text("The person behind Scurry").face(.system(size: 14, weight: .semibold)).foregroundStyle(Color.secondaryText)
                        name(wide: words)
                        Text("Sr. Data Engineer and full-stack developer from Chennai").face(.system(size: 17, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 10) {
                        Link("Website", destination: Links.website).buttonStyle(PillButtonStyle(prominent: true))
                        Link("LinkedIn", destination: Links.linkedIn).buttonStyle(PillButtonStyle())
                        Link("GitHub", destination: Links.github).buttonStyle(PillButtonStyle())
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Scurry makes an ordinary mouse, keyboard and monitor feel at home on a Mac. It's free, and anyone can read its code.").fixedSize(horizontal: false, vertical: true)
                        Text("Version \(UpdateChecker.current). \(Links.copyright)").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                    }
                }.frame(width: words, alignment: .leading).padding(.leading, left)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
    /// The same solid letters as Scurry's name on the home page.
    private func name(wide: CGFloat) -> some View {
        let size = min(wide * 0.31, 130 * scale.layout), text = Text("VIJAY RAJ").font(.system(size: size, weight: .black).width(.compressed)).lineLimit(1).fixedSize()
        return ZStack {
            ForEach(1..<6, id: \.self) { i in text.foregroundStyle(Theme.fill).offset(x: -Double(i) * size * 0.007, y: -Double(i) * size * 0.011) }.accessibilityHidden(true)
            text.foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
        }.padding(.vertical, -size * 0.1)
    }
}
