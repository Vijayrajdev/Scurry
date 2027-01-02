import ScurryCore
import SwiftUI

/// The small window under the menu bar icon: what people reach for most, in one list.
struct MenuPanel: View {
    static let width: CGFloat = 320

    @EnvironmentObject var model: AppModel
    @ObservedObject var displays: DisplayController
    @ObservedObject var keyboards: KeyboardController
    /// Closes the panel and opens the main window, on a page if one is given.
    var open: (Page?) -> Void
    @Environment(\.uiScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if model.updates.newer != nil { VersionLabel(updates: model.updates) }
            ForEach(displays.adjustable.filter { !$0.isBuiltIn }.prefix(2)) { s in
                Divider()
                monitor(s)
            }
            Divider()
            mouse
            let some = keyboards.keyboards.filter { !$0.keyboard.isBuiltIn }.prefix(2)
            if model.config.keyboard.isOn, !some.isEmpty {
                Divider()
                ForEach(some) { k in
                    Toggle(isOn: Binding(get: { model.config.keyboard[k.keyboard, k.name].swapsAlt }, set: { v in _ = keyboards.change(k) { $0.swapsAlt = v } })) {
                        VStack(alignment: .leading, spacing: 1) { Text("Swap Alt and Windows"); Text(k.name).face(.callout).foregroundStyle(Color.secondaryText).lineLimit(1) }
                    }.toggleStyle(TrailingSwitchStyle())
                }
            }
            Divider()
            HStack {
                Button("Open Scurry") { open(nil) }.buttonStyle(PillButtonStyle(prominent: true))
                Spacer()
                Button("Feedback") { open(.support) }.buttonStyle(.plain).foregroundStyle(Color.secondaryText)
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(Color.secondaryText).padding(.leading, 10)
            }
        }
        .controlSize(scale.zoom > 1 ? .regular : .small)
        .padding(18).sized(width: Self.width)
        .foregroundStyle(.ink).tint(Theme.accent).face(.body)
        .onAppear { displays.look(.glance); keyboards.look() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ScurryMark().sized(width: 32, height: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Scurry").face(.headline)
                Text(model.status == .active ? L("On") : model.status.title).face(.callout).foregroundStyle(Color.secondaryText)
            }
            Spacer(minLength: 0)
            switch model.status {
            case .active, .paused:
                Toggle("Scurry", isOn: Binding(get: { !model.isPaused }, set: { on in withAnimation(.smooth) { model.isPaused = !on } })).toggleStyle(.switch).labelsHidden().controlSize(.regular)
            case .needsPermission: Button("Allow…") { model.requestPermission() }.buttonStyle(PillButtonStyle(prominent: true))
            case .failed: Button("Fix…") { open(.home) }.buttonStyle(PillButtonStyle(prominent: true))
            }
        }
    }

    private func monitor(_ s: Screen) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(s.name).face(.headline).lineLimit(1)
            if let b = s.levels.brightness { level("sun.max", L("Brightness of \(s.name)"), b, b.percent) { displays.setBrightness($0, s) } }
            if let v = s.levels.volume { level(s.isMuted ? "speaker.slash" : "speaker.wave.2", L("Volume of \(s.name)"), v, s.isMuted ? L("Muted") : v.percent) { displays.setVolume($0, s) } }
            Picker("Preset", selection: Binding(get: { displays.activePreset ?? "" }, set: { id in if let p = displays.settings.presets.first(where: { $0.id == id }) { displays.use(p) } })) {
                ForEach(displays.settings.presets) { Text($0.title).tag($0.id) }
            }.pickerStyle(.segmented).labelsHidden()
        }
    }
    private func level(_ symbol: String, _ label: String, _ value: Double, _ words: String, _ set: @escaping (Double) -> Void) -> some View {
        LevelSlider(symbol: symbol, label: label, value: value, words: words, set: set)
    }

    private var mouse: some View {
        let scroll = Binding(get: { model.config.defaultProfile.scroll ?? ScrollSettings() }, set: { model.config.defaultProfile.scroll = $0 })
        let speed = PointerGain.multiple(model.config.pointerSpeed ?? PointerSpeed.system)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Scrolling").accessibilityHidden(true)
                Spacer(minLength: 12)
                Picker("Scrolling", selection: Binding(get: { ScrollPreset.matching(scroll.wrappedValue) }, set: { if let p = $0 { scroll.wrappedValue = p.applied(to: scroll.wrappedValue) } })) {
                    if ScrollPreset.matching(scroll.wrappedValue) == nil { Text("Custom").tag(ScrollPreset?.none) }
                    ForEach(ScrollPreset.allCases, id: \.self) { Text($0.title).tag(ScrollPreset?.some($0)) }
                }.labelsHidden().fixedSize().quiet()
            }
            level("cursorarrow.motionlines", L("Pointer speed"), (speed - PointerGain.range.lowerBound) / (PointerGain.range.upperBound - PointerGain.range.lowerBound), "\(speed.formatted(.number.precision(.fractionLength(0...2))))×") { v in
                let m = PointerGain.range.lowerBound + v * (PointerGain.range.upperBound - PointerGain.range.lowerBound)
                model.config.pointerSpeed = PointerGain.speed((m * 20).rounded() / 20)
            }
        }
    }
}
