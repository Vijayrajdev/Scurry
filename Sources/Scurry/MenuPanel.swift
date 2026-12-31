import ScurryCore
import SwiftUI

/// The small window under the menu bar icon: the settings people reach for most, one page each.
struct MenuPanel: View {
    enum Tab: String, CaseIterable, Identifiable {
        case now = "Now", scroll = "Scroll", pointer = "Pointer", buttons = "Buttons"
        var id: Self { self }
        var symbol: String {
            switch self {
            case .now: "sparkles"
            case .scroll: "scroll.fill"
            case .pointer: "cursorarrow.motionlines"
            case .buttons: "computermouse.fill"
            }
        }
    }
    static let size = NSSize(width: 348, height: 452)

    @EnvironmentObject var model: AppModel
    /// Closes the panel and opens the main window, on a page if one is given.
    var open: (Page?) -> Void
    @Local var tab = Tab.now
    @Local var button = 2
    @Local var mouse: ConnectedMouse? = nil
    @Local var spins = 0
    @Namespace private var pill
    @Namespace private var chosen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            tabs.padding(.top, 14)
            Group {
                switch tab {
                case .now: now
                case .scroll: scroll
                case .pointer: pointer
                case .buttons: buttons
                }
            }
            .padding(.horizontal, 16).padding(.top, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .id(tab)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .foregroundStyle(.white).tint(Theme.accent).face(.body)
        .background {
            ZStack {
                Theme.base
                RadialGradient(colors: [Theme.accent.opacity(0.55), .clear], center: .topTrailing, startRadius: 0, endRadius: 280)
                RadialGradient(colors: [Theme.accent.opacity(0.28), .clear], center: .bottomLeading, startRadius: 0, endRadius: 240)
            }.ignoresSafeArea()
        }
        .onAppear { mouse = ConnectedMouse.all().first; if model.config.hasSideButtons { button = 3 } }
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(Tab.allCases) { t in
                Button { withAnimation(reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.26)) { tab = t } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: t.symbol).symbolEffect(.bounce, options: .speed(1.4), value: tab == t)
                        if tab == t { Text(t.rawValue).fixedSize() }
                    }
                    .face(.system(size: 12, weight: .bold)).padding(.horizontal, 13).frame(height: 28)
                    .background { if tab == t { Capsule().fill(Theme.accent).matchedGeometryEffect(id: "tab", in: pill) } }
                    .contentShape(Capsule())
                }.buttonStyle(.plain).help(t.rawValue).accessibilityLabel(t.rawValue).accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }.padding(4).glass(Capsule())
    }

    // MARK: Pages

    private var word: String {
        switch model.status {
        case .active: "On"
        case .paused: "Paused"
        default: "Set up"
        }
    }

    private var now: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .topLeading) {
                MouseArt(selected: model.status == .active ? nil : 0, spins: spins) { n in button = n; withAnimation(.smooth) { tab = .buttons } }
                    .scaleEffect(0.74).rotationEffect(.degrees(20)).frame(width: 160, height: 190)
                    .frame(maxWidth: .infinity, alignment: .trailing).offset(x: 6)
                VStack(alignment: .leading, spacing: 4) {
                    Text(word).textCase(.uppercase).face(.poster(82)).lineLimit(1).minimumScaleFactor(0.5).frame(height: 74).contentTransition(.opacity)
                        .shadow(color: Theme.base.opacity(0.6), radius: 6)
                    Text(model.status.title).face(.system(size: 14, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                    if let mouse { Text(mouse.isBluetooth ? "\(mouse.name), Bluetooth" : mouse.name).face(.callout).foregroundStyle(Color.secondaryText).lineLimit(1) }
                }.frame(maxWidth: 170, alignment: .leading).padding(.top, 22).allowsHitTesting(false)
            }.frame(height: 190)
            mainButton
            HStack(spacing: 10) {
                fact(ScrollPreset.matching(scrolling.wrappedValue)?.title ?? "Custom", "Scrolling", .scroll)
                fact(model.config.pointerSpeed.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "macOS", "Pointer speed", .pointer)
            }
        }
    }

    private func fact(_ value: String, _ label: String, _ target: Tab) -> some View {
        Button { withAnimation(.spring(duration: 0.38, bounce: 0.26)) { tab = target } } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(value).textCase(.uppercase).face(.poster(28)).lineLimit(1).minimumScaleFactor(0.7)
                Text(label).face(.callout).foregroundStyle(Color.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }.buttonStyle(TileButtonStyle())
    }

    @ViewBuilder private var mainButton: some View {
        switch model.status {
        case .active, .paused:
            wide(model.isPaused ? "Resume" : "Pause", model.isPaused ? "play.fill" : "pause.fill") { spins += 1; withAnimation(.smooth) { model.isPaused.toggle() } }
        case .needsApproval: wide("Get approved", "person.badge.key.fill") { open(.approval) }
        case .needsPermission: wide("Open Accessibility settings", "hand.raised.fill") { model.requestPermission() }
        case .failed: wide("Open Scurry", "macwindow") { open(.home) }
        }
    }
    private func wide(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: symbol).frame(maxWidth: .infinity) }.buttonStyle(PillButtonStyle(prominent: true))
    }

    private var scrolling: Binding<ScrollSettings> {
        Binding(get: { model.config.defaultProfile.scroll ?? ScrollSettings() }, set: { model.config.defaultProfile.scroll = $0 })
    }
    private var scroll: some View {
        let current = ScrollPreset.matching(scrolling.wrappedValue)
        return VStack(alignment: .leading, spacing: 12) {
            title("Scrolling", more: .scrolling)
            grid(ScrollPreset.allCases) { p in
                ChoiceTile(title: p.title, detail: p.detail, symbol: p.symbol, isOn: current == p, namespace: chosen) { scrolling.wrappedValue = p.applied(to: scrolling.wrappedValue) }
            }
            VStack(spacing: 8) {
                Toggle("Reverse the wheel direction", isOn: scrolling.reverse)
                Toggle("Stretch at the edges", isOn: scrolling.edgeBounce).disabled(!scrolling.wrappedValue.smooth)
            }.toggleStyle(TrailingSwitchStyle()).controlSize(.small)
        }
    }

    private var pointer: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Pointer", more: .pointer)
            grid(PointerPage.presets.map(\.3)) { value in
                let p = PointerPage.presets.first { $0.3 == value }!
                ChoiceTile(title: p.0, detail: p.1, symbol: p.2, isOn: model.config.pointerSpeed == value, namespace: chosen) { model.config.pointerSpeed = value }
            }
            Toggle("Set my own pointer speed", isOn: Binding(get: { model.config.pointerSpeed != nil }, set: { on in withAnimation(.smooth) { model.config.pointerSpeed = on ? PointerSpeed.system : nil } }))
                .toggleStyle(TrailingSwitchStyle()).controlSize(.small)
        }
    }

    private var buttons: some View {
        let actions = Dictionary(model.config.defaultProfile.mappings.filter { $0.button == button }.map { ($0.trigger, $0.action) }, uniquingKeysWith: { $1 })
        let current = DragSet.matching(actions)
        return VStack(alignment: .leading, spacing: 12) {
            title("Buttons", more: .buttons)
            if model.config.hasSideButtons {
                Picker("Button", selection: $button) { ForEach([2, 3, 4], id: \.self) { n in Text(n == 2 ? "Middle" : buttonName(n)).tag(n) } }.pickerStyle(.segmented).labelsHidden()
            }
            grid(DragSet.choices) { d in
                ChoiceTile(title: d.title, detail: d.detail, symbol: d.symbol, isOn: current == d, namespace: chosen) { model.config.defaultProfile.setDrags(d, button: button) }
            }
            Text("Hold the button and drag.").face(.callout).foregroundStyle(Color.secondaryText)
        }
    }

    // MARK: Pieces

    private func title(_ text: String, more: Page) -> some View {
        HStack(alignment: .center) {
            Text(text).textCase(.uppercase).face(.poster(44)).frame(height: 38).accessibilityAddTraits(.isHeader)
            Spacer()
            Button { open(more) } label: { HStack(spacing: 4) { Text("More"); Image(systemName: "arrow.up.right") }.face(.system(size: 12, weight: .bold)).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(Color.secondaryText).accessibilityLabel("More \(text) settings")
        }
    }
    private func grid<Item: Hashable, Tile: View>(_ items: [Item], @ViewBuilder tile: @escaping (Item) -> Tile) -> some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { i in
                GridRow { ForEach(items[i..<min(i + 2, items.count)], id: \.self) { tile($0) } }
            }
        }
    }
    private var footer: some View {
        HStack(spacing: 18) {
            Button { open(nil) } label: { Label("Open Scurry", systemImage: "macwindow").contentShape(Rectangle()) }
            Spacer()
            Button { open(.support) } label: { Label("Feedback", systemImage: "heart.fill").contentShape(Rectangle()) }
            Button { NSApp.terminate(nil) } label: { Label("Quit", systemImage: "power").contentShape(Rectangle()) }
        }
        .buttonStyle(.plain).face(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryText)
        .padding(.horizontal, 16).frame(height: 40)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.14)).frame(height: 1) }
    }
}
