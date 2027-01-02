import ScurryCore
import SwiftUI

struct DisplaysPage: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var displays: DisplayController
    @Namespace private var chosen
    @Local var tuning: Screen? = nil
    @Local var details: Screen? = nil
    @Local var checking: Screen? = nil
    @Environment(\.uiScale) private var scale
    private var settings: DisplaySettings { model.config.displays }

    var body: some View {
        PageStack {
            PageHeader(title: L("Displays"), subtitle: L("Brightness, colour and sound on the monitors you connect."))
            if !displays.otherApps.isEmpty {
                note("exclamationmark.triangle.fill", L("Also running: \(displays.otherApps.formatted(.list(type: .and)))"), L("Two apps changing the same monitor can work against each other, so Scurry leaves the keyboard's keys to the other one."))
            }
            if model.isPaused, settings.isOn { note("pause.circle.fill", L("Scurry is paused"), L("Resume it to change your displays.")) }
            else if settings.isOn {
                ForEach(displays.off.sorted { $0.key < $1.key }, id: \.key) { d, name in
                    HStack(spacing: 12) {
                        Image(systemName: "display").face(.system(size: 20, weight: .medium)).foregroundStyle(Color.secondaryText).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) { Text(name).face(.headline); Text("Disconnected by Scurry. It also comes back when Scurry quits.").foregroundStyle(Color.secondaryText) }
                        Spacer(minLength: 0)
                        Button("Reconnect") { displays.reconnect(d) }.buttonStyle(PillButtonStyle(prominent: true))
                    }.card()
                }
                if displays.monitors.isEmpty {
                    note("display", displays.isLooking ? L("Looking for monitors…") : L("No external monitor is connected"), L("Connect one and it appears here. Scurry looks after its brightness, contrast and volume."))
                } else {
                    if displays.adjustable.count > 1 { together.reveal(1) }
                    ForEach(displays.monitors) { s in
                        MonitorCard(screen: s, displays: displays, tune: { tuning = s }, showDetails: { details = s }, check: { checking = s }).reveal(1)
                    }
                    presets.reveal(2)
                    AutomaticCard(displays: displays).reveal(3)
                }
            }
            if ExtraLightController.isPossible, settings.isOn { ExtraLightCard(displays: displays, extra: displays.extra) }
            controls.reveal(4)
        }
        .onAppear { displays.look(.glance) }
        .sheet(item: $tuning) { TuneSheet(screen: $0, displays: displays) }
        .sheet(item: $details) { MonitorSheet(screen: $0, displays: displays) }
        .sheet(item: $checking) { CheckSheet(screen: $0, displays: displays) }
    }

    private func note(_ symbol: String, _ title: String, _ detail: String) -> some View { Notice(symbol: symbol, title: title, detail: detail) }

    private var together: some View {
        HStack(spacing: 18) {
            Text("All displays").face(.system(size: 15, weight: .semibold))
            Image(systemName: "sun.min.fill").foregroundStyle(Color.secondaryText).accessibilityHidden(true)
            Slider(value: Binding(get: { displays.together }, set: { displays.together = $0 }), in: 0...1).accessibilityLabel("Brightness of all displays").accessibilityValue(displays.together.percent)
            Image(systemName: "sun.max.fill").foregroundStyle(Color.secondaryText).accessibilityHidden(true)
            Text(displays.together.percent).monospacedDigit().fixedSize().frame(maxWidth: .infinity, alignment: .trailing).sized(width: 50).accessibilityHidden(true)
        }.card()
    }

    private var presets: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Presets").face(.system(size: 15, weight: .semibold))
                Spacer()
                Menu {
                    ForEach(settings.presets) { p in Button("Save to \(p.title)") { displays.keep(in: p.id) } }
                } label: { Label("Save these levels", systemImage: "square.and.arrow.down").pillLabel() }
                    .pillMenu()
            }
            ChoiceGrid(items: settings.presets.map(\.id)) { id in
                let p = settings.presets.first { $0.id == id }!
                ChoiceTile(title: p.title, detail: p.detail(displays), symbol: p.symbol, isOn: displays.activePreset == id, namespace: chosen) { displays.use(p) }
            }
        }.card()
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Keys and mouse").face(.system(size: 15, weight: .semibold))
            option(L("Control displays with Scurry"), L("Turn this off to leave every display to macOS. Your mouse isn't affected."), $model.config.displays.isOn)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Size of each step")
                    Text("How much one turn of the wheel or one key press changes the volume, brightness or contrast. 1% is the most precise.").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }.accessibilityHidden(true)
                Spacer(minLength: 12)
                Picker("Size of each step", selection: $model.config.displays.stepPercent) {
                    ForEach(LevelStep.choices, id: \.self) { Text("\($0)%").tag($0) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            Group {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Brightness changes")
                        Text("For the keys below, and for a mouse button you choose on the Buttons page.").face(.callout).foregroundStyle(Color.secondaryText)
                    }.accessibilityHidden(true)
                    Spacer(minLength: 12)
                    Picker("Brightness changes", selection: $model.config.displays.target) {
                        Text("The display under the pointer").tag(DisplaySettings.Target.pointer)
                        Text("Every display").tag(DisplaySettings.Target.all)
                        Text("Chosen monitors").tag(DisplaySettings.Target.chosen)
                    }.labelsHidden().fixedSize().quiet()
                }
                option(L("Use the Mac's brightness and volume keys"), L("They change your monitor when it's the one in use, and show the percentage. Hold ⇧⌥ for 1% steps. Scurry sees only these special keys, never what you type."), $model.config.displays.usesKeys)
                option(L("Put displays back in place"), L("After sleep or reconnecting, if macOS has moved them."), Binding(get: { settings.keepsLayout }, set: { model.config.displays.keepsLayout = $0; if $0 { displays.keepLayout() } }))
                if !displays.monitors.isEmpty {
                    Label("If a screen is ever too dark to see, press \(RescueKey.title). It works from anywhere.", systemImage: "lifepreserver").foregroundStyle(Color.secondaryText)
                }
            }.disabled(!settings.isOn)
        }.toggleStyle(TrailingSwitchStyle()).card()
    }
}

extension DisplayPreset {
    var symbol: String { switch id { case "day": "sun.max.fill"; case "evening": "sunset.fill"; default: "moon.stars.fill" } }
    @MainActor func detail(_ d: DisplayController) -> String {
        let all = d.monitors.compactMap { levels(for: $0.monitor).brightness }
        return L("Brightness \((all.first ?? brightness).formatted(.percent.precision(.fractionLength(0))))")
    }
}

extension Screen {
    var status: String {
        switch control {
        case .hardware: isMirrored ? L("Mirroring, with its own controls") : L("Using its own controls")
        case .software: L("Software dimming")
        case .mac: L("Controlled by macOS")
        case .none: L("Can't be changed while mirroring")
        }
    }
    var explanation: String? {
        switch control {
        case .hardware, .mac: nil
        case .software: L("This monitor didn't answer, so Scurry darkens the picture instead. Look for DDC/CI in the monitor's own menu and turn it on. Some docks, adapters and TVs never pass it on.")
        case .none: L("This monitor didn't answer, and darkening a mirrored picture would darken your other display too. Look for DDC/CI in the monitor's own menu and turn it on.")
        }
    }
}

private struct MonitorCard: View {
    var screen: Screen
    @ObservedObject var displays: DisplayController
    var tune: () -> Void, showDetails: () -> Void, check: () -> Void
    @Environment(\.uiScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 18 * scale.layout) {
            HStack(alignment: .center, spacing: 12) {
                Text(screen.name).face(.system(size: 18, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                Label(screen.status, systemImage: screen.control == .hardware ? "checkmark.circle.fill" : "circle.lefthalf.filled").face(.callout).foregroundStyle(Color.secondaryText)
            }
            if let e = screen.explanation { Text(e).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
            VStack(spacing: 14) {
                level(L("Brightness"), "sun.max.fill", screen.levels.brightness) { displays.setBrightness($0, screen) }
                level(L("Contrast"), "circle.lefthalf.filled", screen.levels.contrast) { displays.setContrast($0, screen) }
                level(L("Volume"), screen.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", screen.levels.volume) { displays.setVolume($0, screen) }
            }
            Beside(alignment: .center, spacing: 10) {
                HStack(spacing: 10) {
                    if screen.control == .hardware { Button("Tune…", systemImage: "wand.and.stars", action: tune).buttonStyle(PillButtonStyle(prominent: true)) }
                    Button("Check", systemImage: "checklist", action: check).buttonStyle(PillButtonStyle())
                    Button("Options…", systemImage: "slider.horizontal.3", action: showDetails).buttonStyle(PillButtonStyle())
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button(displays.lit == screen.display ? "Light off" : "Face light", systemImage: "light.panel.fill") { displays.toggleFaceLight(screen.display) }.buttonStyle(PillButtonStyle())
                        .help("A bright frame around the screen, for video calls")
                    if !screen.isMirrored {
                        Button(displays.black.contains(screen.display) ? "Bring back" : "Black out", systemImage: "rectangle.fill") { displays.toggleBlackout(screen.display) }.buttonStyle(PillButtonStyle())
                        Button("Disconnect", systemImage: "display.trianglebadge.exclamationmark") { displays.disconnect(screen.display) }.buttonStyle(PillButtonStyle()).labelStyle(.iconOnly).disabled(!displays.canDisconnect(screen.display))
                            .help("Disconnect this display, as if its cable were out")
                    }
                }
            }
            if displays.lit == screen.display {
                SliderRow(title: L("Warmth of the light"), low: L("Cool"), high: L("Warm"), value: Binding(get: { displays.settings.faceLightWarmth }, set: displays.setWarmth), range: 0...1).transition(.opacity)
            }
        }.card().animation(.smooth, value: displays.lit)
    }

    @ViewBuilder private func level(_ title: String, _ symbol: String, _ value: Double?, _ set: @escaping (Double) -> Void) -> some View {
        if let value {
            HStack(spacing: 14) {
                Image(systemName: symbol).face(.system(size: 15, weight: .bold)).sized(width: 24).contentTransition(.symbolEffect(.replace)).accessibilityHidden(true)
                Text(title).fixedSize().frame(maxWidth: .infinity, alignment: .leading).sized(width: 76).accessibilityHidden(true)
                FineStep(label: "\(title) of \(screen.name)", value: value, up: false, set: set)
                Slider(value: Binding(get: { value }, set: set), in: 0...1).accessibilityLabel("\(title) of \(screen.name)").accessibilityValue(value.percent)
                FineStep(label: "\(title) of \(screen.name)", value: value, up: true, set: set)
                Text(title == L("Volume") && screen.isMuted ? L("Muted") : value.percent).monospacedDigit().fixedSize().frame(maxWidth: .infinity, alignment: .trailing).sized(width: 50).accessibilityHidden(true)
            }
        }
    }
}

private struct AutomaticCard: View {
    @ObservedObject var displays: DisplayController
    @EnvironmentObject var model: AppModel
    var body: some View {
        let mode = model.config.displays.automatic
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Change by itself").face(.system(size: 15, weight: .semibold))
                Spacer()
                Picker("Change by itself", selection: $model.config.displays.automatic) {
                    Text("Off").tag(DisplaySettings.Automatic.off)
                    if displays.builtIn?.control == .mac || mode == .follow { Text("Follow the MacBook").tag(DisplaySettings.Automatic.follow) }
                    Text("On a schedule").tag(DisplaySettings.Automatic.schedule)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            switch mode {
            case .off: Text("Your monitors stay at the level you choose.").foregroundStyle(Color.secondaryText)
            case .follow:
                Label(state.0, systemImage: state.1).face(.headline)
                Text("When the MacBook's own screen adapts to the room, your monitors do too. Move a monitor's slider if it isn't quite right, and Scurry learns from it. Tune matches them more closely.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            case .schedule: schedule
            }
        }.card().animation(.smooth, value: mode)
    }
    private var state: (String, String) {
        switch displays.sync {
        case .inSync, .off: (L("In sync"), "checkmark.circle.fill")
        case .changedByYou: (L("Changed by you"), "hand.point.up.left.fill")
        case .paused: (L("Paused while the MacBook's lid is closed"), "pause.circle.fill")
        case .nothingToControl: (L("This monitor can't be controlled"), "exclamationmark.circle.fill")
        }
    }

    private static func offset(_ minutes: Int) -> String {
        minutes == 0 ? L("exactly") : minutes < 0 ? L("\(-minutes) min before") : L("\(minutes) min after")
    }
    private var schedule: some View {
        let sun = DisplayController.sun()
        return VStack(alignment: .leading, spacing: 12) {
            ForEach($model.config.displays.moments) { $m in
                HStack(spacing: 10) {
                    Picker("Preset", selection: $m.preset) { ForEach(model.config.displays.presets) { Text($0.title).tag($0.id) } }.labelsHidden().fixedSize().quiet().accessibilityLabel("Preset")
                    Picker("Starts", selection: Binding(get: { m.start }, set: { m.minutes = $0 == .time ? m.time(sun) : 0; m.start = $0 })) {
                        Text("at a time").tag(DisplayMoment.Start.time); Text("at sunrise").tag(DisplayMoment.Start.sunrise); Text("at sunset").tag(DisplayMoment.Start.sunset)
                    }.labelsHidden().fixedSize().quiet().accessibilityLabel("Starts")
                    if m.start == .time {
                        DatePicker("Time", selection: Binding(get: { Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(m.minutes) * 60) }, set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); m.minutes = c.hour! * 60 + c.minute! }), displayedComponents: .hourAndMinute).labelsHidden()
                    } else {
                        Stepper(value: $m.minutes, in: -180...180, step: 15) { Text(Self.offset(m.minutes)) }.fixedSize()
                    }
                    Spacer(minLength: 0)
                    Text(Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(m.time(sun)) * 60).formatted(date: .omitted, time: .shortened)).monospacedDigit().foregroundStyle(Color.secondaryText)
                    Button("Remove", systemImage: "minus.circle") { withAnimation(.smooth) { model.config.displays.moments.removeAll { $0.id == m.id } } }.labelStyle(.iconOnly).buttonStyle(.plain)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Button("Add a time", systemImage: "plus") { withAnimation(.smooth) { model.config.displays.moments.append(DisplayMoment(.time, 12 * 60, preset: model.config.displays.presets.first?.id ?? "day")) } }.buttonStyle(PillButtonStyle())
                    .disabled(model.config.displays.moments.count >= 8)
                Text("Sunrise and sunset are worked out from your time zone, without using your location, so they can be up to an hour off.").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Only on Macs whose own screen can go much brighter than white.
private struct ExtraLightCard: View {
    @ObservedObject var displays: DisplayController
    @ObservedObject var extra: ExtraLightController
    @EnvironmentObject var model: AppModel
    var body: some View {
        let now = model.config.displays.extraBrightness
        VStack(alignment: .leading, spacing: 14) {
            option(L("Extra brightness on the MacBook's screen"), L("Goes past the usual white, for working outdoors. It uses much more battery and warms the screen, so Scurry rests it when the Mac is hot or the battery is below 20%. Turn it off for HDR films."), Binding(get: { now != nil }, set: { model.config.displays.extraBrightness = $0 ? 1.4 : nil })).toggleStyle(TrailingSwitchStyle())
            if let now {
                SliderRow(title: L("How much"), low: "A little", high: "60% more", value: Binding(get: { now }, set: { model.config.displays.extraBrightness = max($0, 1.05) }), range: 1.05...ExtraLight.most, spoken: { ($0 - 1).percent })
                if extra.now == nil { Label("Resting, because the Mac is hot or its battery is low.", systemImage: "thermometer.medium") }
            }
        }.card().animation(.smooth, value: now != nil)
    }
}

/// Everything about one monitor that people set once.
struct MonitorSheet: View {
    var screen: Screen
    @ObservedObject var displays: DisplayController
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Local var modes: [DisplayMode] = []
    @Local var mode: DisplayMode? = nil
    @Local var confirmsRestore = false
    private var now: Screen { displays.screens.first { $0.display == screen.display } ?? screen }
    private static let presets = [(1, "sRGB"), (2, L("Native")), (4, L("Warm, 5000 K")), (5, L("Neutral, 6500 K")), (6, L("Cool, 7500 K")), (8, L("Very cool, 9300 K")), (11, L("User"))]

    var body: some View {
        let m = displays.saved(now)
        SheetFrame(title: screen.name, width: 600) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !modes.isEmpty, CGDisplayMirrorsDisplay(screen.display) == kCGNullDirectDisplay {
                        row("Resolution", L("Sharp ones draw every point with more than one pixel.")) {
                            Picker("Resolution", selection: Binding(get: { mode?.id ?? "" }, set: { id in if let m = modes.first(where: { $0.id == id }) { displays.setMode(m, now); mode = DisplayMode.current(screen.display) } })) {
                                ForEach(modes) { Text("\($0.size)\($0.isSharp ? L(", sharp") : "")\($0.isNative ? L(", native") : "")\($0.mode.refreshRate > 0 ? ", \(Int($0.mode.refreshRate.rounded())) Hz" : "")").tag($0.id) }
                            }.quiet()
                        }
                    }
                    let sharp = displays.sharpChoices(now)
                    if !sharp.isEmpty {
                        row("Sharp size", L("Draws four times as many points and fits them to the screen, so text is smoother. It uses more graphics power, and protected films may stay black.")) {
                            Picker("Sharp size", selection: Binding(get: { m.sharp }, set: { displays.chooseSharp($0, now) })) {
                                Text("Off").tag(SharpSize?.none)
                                ForEach(sharp, id: \.self) { Text("Like \($0.width) × \($0.height)").tag(SharpSize?.some($0)) }
                                if let s = m.sharp, !sharp.contains(s) { Text("Like \(s.width) × \(s.height)").tag(SharpSize?.some(s)) }
                            }.quiet()
                        }
                    }
                    if let input = now.values[.input]?.now { inputs(m, input) }
                    if let preset = now.values[.colourPreset]?.now {
                        row("Colour preset", L("Your monitor may not have all of these.")) {
                            Picker("Colour preset", selection: Binding(get: { preset }, set: { displays.setColourPreset($0, now) })) {
                                ForEach(Self.presets, id: \.0) { Text($0.1).tag($0.0) }
                                if !Self.presets.contains(where: { $0.0 == preset }) { Text("Number \(preset)").tag(preset) }
                            }.quiet()
                        }
                    }
                    if now.levels.brightness != nil {
                        Divider()
                        SliderRow(title: L("Lowest brightness"), low: "0%", high: "90%", value: Binding(get: { m.lowest }, set: { v in displays.setLimits(now) { $0.lowest = v } }), range: 0...0.9)
                        SliderRow(title: L("Highest brightness"), low: "10%", high: "100%", value: Binding(get: { m.highest }, set: { v in displays.setLimits(now) { $0.highest = v } }), range: 0.1...1)
                    }
                    if now.canDim {
                        SliderRow(title: L("Extra dimming, by Scurry"), low: L("None"), high: L("Darkest"), value: Binding(get: { m.levels.dimming ?? 0 }, set: { displays.setDimming($0, now) }), range: 0...Dimming.most)
                        Text("Goes darker than the monitor can by itself. Screenshots keep their usual brightness.").face(.callout).foregroundStyle(Color.secondaryText)
                    }
                    Divider()
                    Toggle("One of the chosen monitors", isOn: Binding(get: { m.isChosen }, set: { v in displays.remember(now) { $0.isChosen = v } })).toggleStyle(TrailingSwitchStyle())
                    row(L("The screen stays black"), L("Starts the picture again. It can flash for a few seconds.")) { Button("Restart the picture") { displays.restart(now) }.disabled(now.isMirrored) }
                    if m.original != nil {
                        row(L("Start over"), L("Puts back the brightness, contrast and colours this monitor had before Scurry.")) { Button("Restore original…") { confirmsRestore = true } }
                    }
                }.padding(.trailing, 12)
            }.scrollIndicators(ScrollBars.visibility).sized(height: 430)
            HStack { Spacer(); Button("Done") { dismiss() }.buttonStyle(PillButtonStyle(prominent: true)).keyboardShortcut(.defaultAction) }
        }
        .onAppear { modes = DisplayMode.all(screen.display); mode = DisplayMode.current(screen.display) }
        .alert("Restore \(screen.name)?", isPresented: $confirmsRestore) {
            Button("Restore") { displays.restoreOriginal(now) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Its brightness, contrast and colours go back to how they were when Scurry first saw it. Your tuning for it is cleared.") }
    }

    private func row<C: View>(_ title: String, _ detail: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) { Text(title); Text(detail).face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 8)
            control().labelsHidden().fixedSize()
        }
    }

    private func inputs(_ m: MonitorSettings, _ input: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            row(L("Input"), m.input(now: input).map { L("Showing \($0.title) now.") } ?? L("Your monitor calls this input number \(input).")) {
                Menu("Switch to") { ForEach(m.inputs, id: \.self) { i in Button(i.title) { displays.switchInput(i, now) }.disabled(m.code(i) == input) } }.quiet()
            }
            DisclosureGroup("Inputs to use, and their numbers") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(DisplayInput.allCases, id: \.self) { i in
                        HStack {
                            Toggle(i.title, isOn: Binding(get: { m.inputs.contains(i) }, set: { v in displays.remember(now) { $0.setInput(i, used: v) } })).toggleStyle(.checkbox)
                            Spacer()
                            TextField("Number", value: Binding(get: { m.code(i) }, set: { v in displays.remember(now) { $0.setCode(v, for: i) } }), format: .number).frame(width: 64).multilineTextAlignment(.trailing).accessibilityLabel("Number for \(i.title)")
                        }
                    }
                    Text("Change a number only if switching goes to the wrong place. Some monitors use numbers of their own.").face(.callout).foregroundStyle(Color.secondaryText)
                }.padding(.top, 8)
            }
        }
    }
}

/// How well a display is running, in plain words.
struct CheckSheet: View {
    var screen: Screen
    @ObservedObject var displays: DisplayController
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let c = { var c = DisplayMode.check(screen.display); c.answers = screen.control == .hardware; return c }()
        SheetFrame(title: L("How \(screen.name) is running"), width: 560) {
            VStack(alignment: .leading, spacing: 10) {
                fact(L("Picture"), L("\(c.width) × \(c.height)\(c.isSharp ? L(", sharp") : "")"))
                if c.nativeWidth > 0 { fact(L("The screen's own pixels"), L("\(c.nativeWidth) × \(c.nativeHeight)\(c.pixelsPerInch > 0 ? L(", \(c.pixelsPerInch) per inch") : "")")) }
                if c.hertz > 0 { fact(L("Refresh rate"), L("\(Int(c.hertz.rounded())) times a second")) }
                if let i = screen.values[.input]?.now, let input = displays.saved(screen).input(now: i) { fact(L("Connection"), L("\(input.title), according to the monitor")) }
                fact(L("Scurry's control"), screen.status)
            }.padding(16).background(Theme.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            if c.advice.isEmpty { Label("Everything looks right.", systemImage: "checkmark.circle.fill").face(.headline) }
            ForEach(Array(c.advice.enumerated()), id: \.offset) { _, a in
                HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: "lightbulb.fill"); Text(a.text).fixedSize(horizontal: false, vertical: true) }
            }
            HStack { Spacer(); Button("Done") { dismiss() }.buttonStyle(PillButtonStyle(prominent: true)).keyboardShortcut(.defaultAction) }
        }
    }
    private func fact(_ title: String, _ value: String) -> some View {
        HStack { Text(title).foregroundStyle(Color.secondaryText); Spacer(); Text(value).fontWeight(.semibold) }.accessibilityElement(children: .combine)
    }
}

private extension DisplayCheck.Advice {
    var text: String {
        switch self {
        case .mirrored: L("This monitor is copying another display, so its picture is stretched to fit. Use it as a separate display to get its own sharpness.")
        case .belowNative: L("The picture uses fewer pixels than the screen has, which looks soft. Choose the native resolution under Options.")
        case .fasterRate(let n): L("This monitor can go up to \(n) times a second here. Choose it under Options for smoother movement.")
        case .softText: L("Text may look small or soft at this size. Choose a sharp size under Options.")
        case .noAnswer: L("The monitor doesn't answer Scurry. Look for DDC/CI in its own menu, or try connecting it straight to the Mac.")
        }
    }
}
