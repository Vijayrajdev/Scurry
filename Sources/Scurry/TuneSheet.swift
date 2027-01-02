import AppKit
import ScurryCore
import SwiftUI

/// Matches a monitor with the MacBook by eye, one step at a time. Nothing is kept until the end.
struct TuneSheet: View {
    enum Step: Int, CaseIterable { case prepare, signal, brightness, white, contrast, profile, compare }
    var screen: Screen
    @ObservedObject var displays: DisplayController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Local var step = Step.prepare
    @Local var round = 0
    @Local var pairs: [BrightnessMatch.Pair] = []
    @Local var before: [DDC.Control: Int] = [:]
    @Local var beforeProfile: String? = nil
    @Local var macBefore: Double? = nil
    @Local var profiles: [ColourProfiles.Profile] = []
    @Local var profile: String? = nil
    @Local var showsBefore = false
    @Local var after: [DDC.Control: Int] = [:]
    @Local var isKept = false
    @Local var patches = PatchWindows()

    private static let tuned: [DDC.Control] = [.brightness, .contrast, .red, .green, .blue]
    /// The MacBook's brightness in each round.
    private static let rounds = [0.25, 0.5, 0.8]
    private var now: Screen { displays.screens.first { $0.display == screen.display } ?? screen }
    private var hasMac: Bool { displays.builtIn?.control == .mac }
    private var steps: [Step] {
        Step.allCases.filter {
            switch $0 {
            case .brightness: hasMac && now.levels.brightness != nil
            case .white: hasMac && displays.colours(now) != nil
            case .contrast: now.levels.contrast != nil
            default: true
            }
        }
    }

    var body: some View {
        SheetFrame(title: title, width: 620) {
            Group {
                switch step {
                case .prepare: prepare
                case .signal: signal
                case .brightness: brightness
                case .white: white
                case .contrast: contrast
                case .profile: profilePicker
                case .compare: compare
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).sized(height: 400)
            .id("\(step)\(round)").transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 24)), removal: .opacity))
            buttons
        }
        .onAppear(perform: begin)
        .onDisappear(perform: end)
        .onChange(of: step) { showPatch() }
        .task { profiles = await Task.detached { ColourProfiles.installed() }.value }
    }

    private var title: String {
        switch step {
        case .prepare: L("Tune \(screen.name)")
        case .signal: L("Check the picture")
        case .brightness: L("Match the brightness")
        case .white: L("Match the white")
        case .contrast: L("Check the contrast")
        case .profile: L("Choose a colour profile")
        case .compare: L("Before and after")
        }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(steps, id: \.self) { s in Capsule().fill(s.rawValue <= step.rawValue ? Theme.accent : .ink.opacity(0.25)).sized(width: s == step ? 26 : 12, height: 5) }
            }.accessibilityElement(children: .ignore).accessibilityLabel("Step \((steps.firstIndex(of: step) ?? 0) + 1) of \(steps.count)")
            Spacer()
            if step == .compare {
                Button("Undo everything") { dismiss() }.buttonStyle(PillButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Keep") { keep() }.buttonStyle(PillButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            } else {
                Button("Cancel") { dismiss() }.buttonStyle(PillButtonStyle()).keyboardShortcut(.cancelAction)
                if step != .prepare { Button("Back") { back() }.buttonStyle(PillButtonStyle()) }
                if step != .prepare, step != .signal { Button("Skip") { skip() }.buttonStyle(PillButtonStyle()) }
                Button(step == .brightness ? "They match" : step == .white ? "Looks right" : "Next") { next() }.buttonStyle(PillButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: Steps

    private func words(_ s: String) -> some View { Text(s).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
    private func item(_ symbol: String, _ s: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) { Image(systemName: symbol).sized(width: 22); Text(s).fixedSize(horizontal: false, vertical: true) }
    }

    private var prepare: some View {
        VStack(alignment: .leading, spacing: 16) {
            words(L("About five minutes. Place the monitor beside your MacBook, in the light you usually work in."))
            item("slider.horizontal.3", L("In the monitor's own menu, turn off dynamic contrast, eco mode and automatic brightness."))
            item("paintpalette.fill", L("In the same menu, choose its User, sRGB or P3 picture mode."))
            item("moon.fill", L("In System Settings > Displays, turn off True Tone and Night Shift for now. Both change what white looks like."))
            words(L("The screens can be closely matched, but not identical. That depends on the monitor's panel. You can undo everything at the end, and Scurry always keeps the monitor's first settings."))
            if !hasMac { words(L("This Mac has no screen of its own to match, so Scurry skips those steps.")) }
        }
    }

    private var signal: some View {
        let c = DisplayMode.check(screen.display)
        return VStack(alignment: .leading, spacing: 16) {
            item("aspectratio.fill", L("\(c.width) × \(c.height)\(c.isSharp ? L(", sharp") : "")"))
            if c.hertz > 0 { item("waveform.path", L("\(Int(c.hertz.rounded())) times a second")) }
            if c.isMirrored { item("rectangle.on.rectangle", L("The monitor is copying another display. You can still match brightness and white, and its sharpness is best as a separate display.")) }
            else if !c.isNative { item("exclamationmark.triangle.fill", L("It isn't using all its pixels, so it looks softer than it could. You can change that under Options, then come back.")) }
            else { item("checkmark.circle.fill", L("It's using all its pixels.")) }
        }
    }

    private func patch(_ colour: Color) -> some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(colour).sized(height: 190)
    }

    private var brightness: some View {
        VStack(alignment: .leading, spacing: 16) {
            words(L("Round \(round + 1) of \(Self.rounds.count). Look at the grey on both screens, and move the slider until they're equally bright. Looking with half-closed eyes helps."))
            patch(Color(white: 0.55))
            SliderRow(title: L("Monitor brightness"), low: L("Darker"), high: L("Brighter"), value: Binding(get: { now.levels.brightness ?? 0 }, set: { displays.tryBrightness($0, now) }), range: 0...1)
            if (now.levels.brightness ?? 0) >= 0.99 { words(L("That's the monitor's brightest. If the MacBook still looks brighter, this is as close as it gets.")) }
        }
    }

    private var white: some View {
        VStack(alignment: .leading, spacing: 16) {
            words(L("Compare the white on both screens. How does the monitor look beside the MacBook? Choose until it looks right."))
            patch(.white)
            HStack(spacing: 10) {
                ForEach(WhiteTint.allCases, id: \.self) { t in
                    Button(t.title) { if let c = displays.colours(now) { displays.setColours(t.corrected(c, most: now.values[.red]?.max ?? 100), now, saving: false) } }.buttonStyle(PillButtonStyle())
                }
            }
            HStack(spacing: 16) {
                if let c = displays.colours(now) { Text("Red \(c.red), green \(c.green), blue \(c.blue)").face(.callout).monospacedDigit().foregroundStyle(Color.secondaryText) }
                Spacer()
                Button("Start this step again") { for c in [DDC.Control.red, .green, .blue] { if let v = before[c] { displays.setRaw(c, v, now) } } }.buttonStyle(.plain).underline()
            }
        }
    }

    private var contrast: some View {
        VStack(alignment: .leading, spacing: 16) {
            words(L("On the monitor, you should be able to make out every square. If the lightest ones are lost in the white, lower the contrast until they appear."))
            ContrastPatch().sized(height: 190)
            SliderRow(title: L("Contrast"), low: L("Lower"), high: L("Higher"), value: Binding(get: { now.levels.contrast ?? 0 }, set: { displays.setRaw(.contrast, now.values[.contrast]?.raw($0) ?? 0, now) }), range: 0...1)
        }
    }

    private var profilePicker: some View {
        VStack(alignment: .leading, spacing: 16) {
            words(L("A profile tells macOS which colours the monitor can show. If you have a colour meter, choose the profile it made. If you're not sure, leave this as it is."))
            Picker("Colour profile", selection: Binding(get: { profile }, set: { choose($0) })) {
                Text("The one it already had").tag(String?.none)
                Divider()
                ForEach(profiles) { Text($0.name).tag(String?.some($0.path)) }
            }.fixedSize().quiet()
        }
    }

    private var compare: some View {
        VStack(alignment: .leading, spacing: 16) {
            words(L("Switch back and forth, and look at the white, the grey and the faces in a photo you know."))
            HStack(spacing: 12) { patch(.white); patch(Color(white: 0.55)); patch(Color(white: 0.2)) }
            Picker("Show", selection: Binding(get: { showsBefore }, set: { show(before: $0) })) { Text("Before").tag(true); Text("After").tag(false) }.pickerStyle(.segmented).labelsHidden().fixedSize()
        }
    }

    // MARK: Moving

    private func begin() {
        displays.isTuning = true
        before = raw()
        beforeProfile = displays.saved(screen).profile; profile = beforeProfile
        macBefore = displays.macNow
    }
    private func raw() -> [DDC.Control: Int] { Dictionary(uniqueKeysWithValues: Self.tuned.compactMap { c in now.values[c].map { (c, c == .brightness ? $0.raw(now.levels.brightness ?? $0.level) : $0.now) } }) }
    private func apply(_ v: [DDC.Control: Int]) {
        for (c, x) in v where c != .brightness { displays.setRaw(c, x, now) }
        if let b = v[.brightness], let most = now.values[.brightness]?.max, most > 0 { displays.tryBrightness(Double(b) / Double(most), now) }
    }
    private func choose(_ path: String?) { if displays.useProfile(path, screen) { profile = path } }

    private func move(_ change: () -> Void) { withAnimation(.spring(duration: 0.4, bounce: 0.12), change) }
    private func go(_ offset: Int) {
        let i = (steps.firstIndex(of: step) ?? 0) + offset
        guard steps.indices.contains(i) else { return }
        let to = steps[i]
        if to == .brightness { round = offset > 0 ? 0 : Self.rounds.count - 1; displays.setMac(Self.rounds[round]) }
        if to == .white { displays.setMac(0.6); displays.tryBrightness(BrightnessMatch(pairs.isEmpty ? BrightnessMatch.guess.pairs : pairs).level(0.6), now) }
        if to == .compare { after = raw(); showsBefore = false }
        move { step = to }
    }
    private func next() {
        if step == .brightness {
            // The room may have changed it since, so use what it really is.
            let p = BrightnessMatch.Pair(mac: displays.macNow ?? Self.rounds[round], monitor: now.levels.brightness ?? 0)
            if pairs.indices.contains(round) { pairs[round] = p } else { pairs.append(p) }
            if round < Self.rounds.count - 1 { displays.setMac(Self.rounds[round + 1]); move { round += 1 }; return }
        }
        go(1)
    }
    private func back() {
        if step == .brightness, round > 0 { displays.setMac(Self.rounds[round - 1]); move { round -= 1 }; return }
        if step == .compare, showsBefore { show(before: false) }
        go(-1)
    }
    private func skip() {
        if step == .brightness { pairs = []; if let b = before[.brightness] { apply([.brightness: b]) } }
        if step == .white { apply(before.filter { [.red, .green, .blue].contains($0.key) }) }
        if step == .contrast { apply(before.filter { $0.key == .contrast }) }
        if step == .profile, profile != beforeProfile { choose(beforeProfile) }
        go(1)
    }
    private func show(before b: Bool) {
        showsBefore = b
        apply(b ? before : after)
        if profile != beforeProfile { displays.useProfile(b ? beforeProfile : profile, screen) }
    }
    private func showPatch() {
        // A mirrored monitor already shows this window.
        guard !screen.isMirrored else { return }
        switch step {
        case .brightness: patches.show(Color(white: 0.55))
        case .white: patches.show(Color.white)
        case .contrast: patches.show(ContrastPatch())
        default: patches.hide()
        }
    }

    private func keep() {
        if showsBefore { show(before: false) }
        isKept = true
        displays.remember(now) {
            if !pairs.isEmpty { $0.match = BrightnessMatch(pairs) }
            if let c = displays.colours(now), [DDC.Control.red, .green, .blue].contains(where: { after[$0] != before[$0] }) { $0.colours = c }
            if after[.contrast] != before[.contrast] { $0.levels.contrast = now.levels.contrast }
        }
        if !pairs.isEmpty { displays.settings.automatic = .follow }
        dismiss()
    }
    private func end() {
        patches.hide()
        if !isKept { apply(before); if profile != beforeProfile { displays.useProfile(beforeProfile, screen) } }
        if let macBefore { displays.setMac(macBefore) }
        displays.isTuning = false
    }
}

extension WhiteTint {
    var title: String { switch self { case .blue: L("Too blue"); case .yellow: L("Too yellow"); case .green: L("Too green"); case .pink: L("Too pink") } }
}

/// Squares close to white and close to black.
private struct ContrastPatch: View {
    var body: some View {
        VStack(spacing: 0) {
            row(Color.white, [0.90, 0.93, 0.95, 0.965, 0.975, 0.985])
            row(Color.black, [0.12, 0.09, 0.07, 0.05, 0.035, 0.02])
        }.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    private func row(_ back: Color, _ shades: [Double]) -> some View {
        HStack(spacing: 14) { ForEach(shades, id: \.self) { Rectangle().fill(Color(white: $0)) } }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).background(back)
    }
}

/// The same patch on every display except the one with the sheet.
@MainActor final class PatchWindows {
    private var panels: [NSPanel] = []
    func show<V: View>(_ view: V) {
        hide()
        let here = NSApp.keyWindow?.screen ?? NSScreen.main
        for s in NSScreen.screens where s != here {
            let size = CGSize(width: min(900, s.frame.width * 0.7), height: min(520, s.frame.height * 0.6))
            let p = ScreenCovers.make(CGRect(x: s.frame.midX - size.width / 2, y: s.frame.midY - size.height / 2, width: size.width, height: size.height), NSHostingView(rootView: view.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))))
            p.level = .floating
            p.orderFrontRegardless(); panels.append(p)
        }
    }
    func hide() { panels.forEach { $0.orderOut(nil) }; panels = [] }
}
