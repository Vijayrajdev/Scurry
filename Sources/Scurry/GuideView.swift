import ScurryCore
import SwiftUI

/// Six short steps the first time Scurry opens. It fills the window, so there's one thing to do at a time.
struct GuideView: View {
    enum Step: Int, CaseIterable {
        case allow, press, feel, drag, keys, displays
        var word: String {
            switch self {
            case .allow: L("Allow")
            case .press: L("Press")
            case .feel: L("Scroll")
            case .drag: L("Drag")
            case .keys: L("Keyboard")
            case .displays: L("Displays")
            }
        }
    }

    @EnvironmentObject var model: AppModel
    @ObservedObject var keyboards: KeyboardController
    @ObservedObject var displays: DisplayController
    @Local var step = Step.allow
    /// Mouse buttons pressed so far in this step.
    @Local var found: Set<Int> = []
    @Local var lastPressed: Int? = nil
    @Local var tried: (trigger: Trigger, action: Action)? = nil
    @Local var spins = 0
    @Local var monitor: Any? = nil
    @Namespace private var chosen
    @Environment(\.uiScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let k = scale.layout
        VStack(spacing: 0) {
            progress.padding(.top, 24)
            HStack(alignment: .center, spacing: (scale.isCompact ? 20 : 40) * k) {
                VStack(alignment: .leading, spacing: (scale.isCompact ? 12 : 18) * k) {
                    words
                }.frame(maxWidth: .infinity, alignment: .leading)
                picture.sized(width: scale.isCompact ? 250 : 380)
            }
            .id(step)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(x: 40)))
            .frame(maxWidth: 1000 * k, maxHeight: .infinity).padding(.horizontal, (scale.isCompact ? 26 : 48) * k)
            bottom
        }
        .onChange(of: model.hasPermission) { _, on in
            guard on, step == .allow else { return }
            spins += 1
            // Long enough to see that it worked.
            Task { try? await Task.sleep(for: .seconds(1)); if step == .allow { go(.press) } }
        }
        .onChange(of: step) { _, s in
            listen(s)
            if s == .keys { keyboards.look() }
            if s == .displays { displays.look(.glance) }
        }
        .onDisappear { listen(nil) }
    }

    private func go(_ s: Step) { withAnimation(reduceMotion ? .smooth(duration: 0.25) : .spring(duration: 0.5, bounce: 0.2)) { step = s } }
    private func finish() { listen(nil); withAnimation(.smooth) { model.showsGuide = false } }

    /// Only the steps that ask for a press listen for one.
    private func listen(_ s: Step?) {
        model.engine.captureNextButton(nil)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        model.practise(nil)
        switch s {
        case .press:
            // The engine sees presses while it's running; the window sees them without permission.
            captureNext()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .otherMouseDown) { e in pressed(e.buttonNumber); return nil }
        case .drag:
            tried = nil
            model.practise { action, _, trigger in
                spins += 1
                withAnimation(.spring(duration: 0.4, bounce: 0.3)) { tried = (trigger, action) }
            }
        default: break
        }
    }
    private func captureNext() {
        model.engine.captureNextButton { n in Task { @MainActor in
            guard step == .press, model.showsGuide else { return }
            pressed(n); captureNext()
        } }
    }
    private func pressed(_ n: Int) {
        guard n >= 2 else { return }
        if n > 2, !model.config.hasSideButtons { model.config.setSideButtons(true) }
        if n == 2 { spins += 1 }
        withAnimation(.spring(duration: 0.4, bounce: 0.35)) { found.insert(n); lastPressed = n }
    }

    // MARK: Words

    @ViewBuilder private var words: some View {
        switch step {
        case .allow:
            text(L("Let Scurry change what your mouse does"), model.hasPermission
                 ? L("Scurry has the permission it needs.")
                 : L("macOS asks for this with any app that works with your mouse. Open the settings and turn on Scurry in the list. This page moves on by itself."))
            if model.hasPermission { Label("Allowed", systemImage: "checkmark.circle.fill").face(.system(size: 15, weight: .semibold)) }
            else { Button("Open Accessibility settings", systemImage: "hand.raised.fill") { model.requestPermission() }.buttonStyle(PillButtonStyle(prominent: true)) }
            Text("Scurry ignores your typing and your left and right clicks, and never sends anything about you.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
        case .press:
            text(L("Press each extra button"), L("Point at this window and press the wheel, then any buttons on the side."))
            HStack(spacing: 8) {
                ForEach(Set([2] + (model.config.hasSideButtons ? [3, 4] : []) + found).sorted(), id: \.self) { n in
                    Label(buttonName(n), systemImage: found.contains(n) ? "checkmark" : "circle.dashed").contentTransition(.symbolEffect(.replace))
                        .face(.system(size: 14, weight: .bold)).fixedSize().padding(.horizontal, Words.areTall ? 9 : 14).padding(.vertical, 9)
                        .foregroundStyle(found.contains(n) ? .white : .ink).background(found.contains(n) ? Theme.fill : Theme.raised, in: Capsule())
                        .accessibilityLabel(found.contains(n) ? L("\(buttonName(n)), found") : L("\(buttonName(n)), not pressed yet"))
                }
            }
            Toggle("My mouse has side buttons", isOn: Binding(get: { model.config.hasSideButtons }, set: { on in withAnimation(.smooth) { model.config.setSideButtons(on) } }))
                .toggleStyle(TrailingSwitchStyle()).sized(width: 300)
        case .feel:
            let scrolling = Binding(get: { model.config.defaultProfile.scroll ?? ScrollSettings() }, set: { model.config.defaultProfile.scroll = $0 })
            let current = ScrollPreset.matching(scrolling.wrappedValue)
            text(L("Pick how scrolling feels"), L("Choose one, then try your wheel on the numbers."))
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach([[ScrollPreset.trackpad, .reading], [.precise, .fast]], id: \.self) { row in
                    GridRow { ForEach(row, id: \.self) { p in
                        ChoiceTile(title: p.title, detail: p.detail, symbol: p.symbol, isOn: current == p, namespace: chosen) { scrolling.wrappedValue = p.applied(to: scrolling.wrappedValue) }
                    } }
                }
            }
            Toggle("Reverse the wheel direction", isOn: scrolling.reverse).toggleStyle(TrailingSwitchStyle())
        case .drag:
            if let n = gestureButton {
                text(L("Hold \(n == 2 ? L("the wheel") : buttonName(n)) and drag"), L("Move the mouse left or right while you hold it down. This is practice, so nothing else on your Mac moves."))
            } else {
                text(L("Hold a button and drag"), L("You don't have any gestures yet. Add some on the Buttons page."))
            }
            HStack(spacing: 12) {
                Image(systemName: tried?.action.symbol ?? "hand.draw.fill").face(.system(size: 18, weight: .bold)).contentTransition(.symbolEffect(.replace)).foregroundStyle(tried == nil ? .ink : .white)
                    .sized(width: 44, height: 44).background(tried == nil ? Theme.raised : Theme.fill, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(tried?.action.title ?? (model.status == .active ? L("Waiting for you to try") : L("Scurry isn't on yet"))).face(.system(size: 15, weight: .bold))
                    Text(tried.map { "You did: \($0.trigger.title.lowercased())" } ?? (model.status == .active ? "You can also skip this." : "Go back to the first step to allow it.")).foregroundStyle(Color.secondaryText)
                }
            }.accessibilityElement(children: .combine)
        case .keys:
            if let k = keyboard {
                text(L("Make your keyboard feel like a Mac's"), L("Turn on what you'd like for \(k.name). You can change any other key later."))
                VStack(alignment: .leading, spacing: 14) {
                    option(L("Put Command beside the space bar"), L("Alt and the Windows key trade places."), setting(k, \.swapsAlt))
                    option(L("Use F1 to F12 as on a MacBook"), L("Brightness, Spotlight, playback and volume."), setting(k, \.mediaRow))
                }.toggleStyle(TrailingSwitchStyle())
                Text("macOS changes the keys itself, so Scurry never sees what you type.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            } else {
                text(L("Make any keyboard feel like a Mac's"), L("Connect a Windows keyboard and its choices appear here. Or carry on, and find them later on the Keyboard page."))
            }
        case .displays:
            if let s = firstMonitor {
                text(L("Change your monitor from here"), L("Move the slider and watch \(s.name)."))
                ForEach(displays.monitors.filter { $0.levels.brightness != nil }.prefix(2)) { m in
                    HStack(spacing: 12) {
                        Image(systemName: "sun.max.fill").face(.system(size: 15, weight: .bold)).accessibilityHidden(true)
                        if displays.monitors.count > 1 { Text(m.name).lineLimit(1).sized(width: 110) }
                        Slider(value: Binding(get: { m.levels.brightness ?? 1 }, set: { displays.setBrightness($0, m) }), in: 0...1).accessibilityLabel("Brightness of \(m.name)").accessibilityValue((m.levels.brightness ?? 1).percent)
                        Text((m.levels.brightness ?? 1).percent).monospacedDigit().fixedSize().frame(maxWidth: .infinity, alignment: .trailing).sized(width: 46).accessibilityHidden(true)
                    }
                }
                if s.control == .software { Text("It didn't answer, so Scurry darkens its picture instead.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
            } else {
                text(L("Change any monitor from here"), L("Connect one and its brightness appears here. Or carry on, and find it later on the Displays page."))
            }
            VStack(alignment: .leading, spacing: 14) {
                option(L("Use the Mac's brightness and volume keys"), L("For your monitors too. Scurry sees only these special keys."), $model.config.displays.usesKeys)
                Toggle("Open Scurry at login", isOn: Binding(get: { model.launchesAtLogin }, set: model.setLaunchAtLogin))
            }.toggleStyle(TrailingSwitchStyle())
        }
    }

    /// The first keyboard made for Windows. Apple's own are already laid out this way.
    private var keyboard: ConnectedKeyboard? { keyboards.keyboards.first { !$0.keyboard.isBuiltIn && ![0x05AC, 0x004C].contains($0.keyboard.vendor) } }
    private var firstMonitor: Screen? { displays.monitors.first { $0.levels.brightness != nil } }
    private func setting(_ k: ConnectedKeyboard, _ path: WritableKeyPath<KeyboardSettings, Bool>) -> Binding<Bool> {
        Binding(get: { model.config.keyboard[k.keyboard, k.name][keyPath: path] }, set: { v in
            withAnimation(.spring(duration: 0.45, bounce: 0.2)) { if let problem = keyboards.change(k, { $0[keyPath: path] = v }) { model.message = problem } }
        })
    }

    private func text(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).face(.poster(Words.areTall ? 34 : 46)).accessibilityAddTraits(.isHeader).fixedSize(horizontal: false, vertical: true)
            Text(detail).face(.title3).foregroundStyle(Color.secondaryText).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Pictures

    /// The first button with a drag gesture, side buttons before the wheel.
    private var gestureButton: Int? {
        let drags = Set(model.config.defaultProfile.mappings.filter { $0.held.isEmpty && Trigger.drags.contains($0.trigger) && $0.action != .disabled }.map(\.button))
        return (model.config.hasSideButtons ? [3, 4, 2] : [2]).first(where: drags.contains)
    }

    private var height: CGFloat { scale.isCompact ? 300 : 400 }
    @ViewBuilder private var picture: some View {
        switch step {
        case .allow: MouseArt(selected: model.hasPermission ? nil : 0, spins: spins) { _ in }.scaleEffect((scale.isCompact ? 0.95 : 1.3) * scale.layout).sized(height: height)
        case .press: MouseArt(selected: lastPressed ?? 0, spins: spins) { _ in }.scaleEffect((scale.isCompact ? 0.95 : 1.3) * scale.layout).sized(height: height)
        case .feel: TryScrolling(height: height)
        case .drag:
            let b = gestureButton ?? 2
            MouseStage(button: b, actions: model.config.defaultProfile.actions(for: b), onSelect: { _ in }).sized(height: height)
        case .keys:
            let now = keyboard.map { model.config.keyboard[$0.keyboard, $0.name] }
            CornerKeys(isSwapped: now?.swapsAlt ?? true, hasMedia: now?.mediaRow ?? true).sized(height: height)
        case .displays: MonitorArt(level: firstMonitor?.levels.brightness ?? 0.8).sized(height: height)
        }
    }

    // MARK: Moving around

    private var progress: some View {
        HStack(spacing: 8) {
            ForEach(Step.allCases, id: \.self) { s in
                Capsule().fill(s.rawValue <= step.rawValue ? Theme.accent : .ink.opacity(0.2)).sized(width: s == step ? 56 : 28, height: 6)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
    }

    private var bottom: some View {
        HStack(spacing: 12) {
            Button("Skip the guide", action: finish).buttonStyle(.plain).foregroundStyle(Color.secondaryText)
            Spacer()
            if let back = Step(rawValue: step.rawValue - 1) { Button("Back") { go(back) }.buttonStyle(PillButtonStyle()) }
            if let next = Step(rawValue: step.rawValue + 1) {
                let waiting = step == .allow && !model.hasPermission
                Button(waiting ? "Do this later" : "Continue") { go(next) }.buttonStyle(PillButtonStyle(prominent: !waiting)).keyboardShortcut(.defaultAction)
            } else {
                Button("Start using Scurry", action: finish).buttonStyle(PillButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }.frame(maxWidth: 1000 * scale.layout).padding(.horizontal, (scale.isCompact ? 26 : 48) * scale.layout).padding(.bottom, 26 * scale.layout).padding(.top, 10)
    }
}

/// The keys a Windows keyboard has in a different place, large enough to see them move.
private struct CornerKeys: View {
    var isSwapped: Bool, hasMedia: Bool
    @Namespace private var keys
    @Environment(\.uiScale) private var scale
    var body: some View {
        let u = (scale.isCompact ? 54.0 : 82.0) * scale.layout, gap = 9 * scale.layout
        VStack(alignment: .leading, spacing: gap) {
            HStack(spacing: gap) {
                ForEach(Array(["sun.min.fill", "sun.max.fill", "rectangle.3.group.fill", "magnifyingglass"].enumerated()), id: \.offset) { i, symbol in
                    cap(u, u * 0.72, isOn: hasMedia) { if hasMedia { Image(systemName: symbol).transition(.opacity) } else { Text("F\(i + 1)").transition(.opacity) } }
                }
            }
            HStack(spacing: gap) {
                cap(u, u, isOn: false) { Text("⌃") }
                ForEach(isSwapped ? ["⌥", "⌘"] : ["⌘", "⌥"], id: \.self) { k in cap(u, u, isOn: isSwapped) { Text(k) }.matchedGeometryEffect(id: k, in: keys) }
                cap(u, u, isOn: false) { Text("space").face(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 4) }
            }
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(isSwapped ? "Command is beside the space bar" : "Option is beside the space bar")
    }
    private func cap(_ w: CGFloat, _ h: CGFloat, isOn: Bool, @ViewBuilder _ label: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14 * scale.layout, style: .continuous)
        return label().face(.system(size: 22, weight: .semibold)).foregroundStyle(isOn ? .white : .ink).frame(width: w, height: h)
            .background(isOn ? Theme.fill : Theme.raised, in: shape).overlay(shape.strokeBorder(Theme.line))
    }
}

/// A monitor as bright as the slider says.
private struct MonitorArt: View {
    var level: Double
    @Environment(\.uiScale) private var scale
    private static var picture: NSImage { DeskModel.once("picture") { DeskModel.silk(960, 600) } }
    var body: some View {
        let k = scale.layout, w = (scale.isCompact ? 244.0 : 370.0) * k, shape = RoundedRectangle(cornerRadius: 18 * k, style: .continuous)
        VStack(spacing: 0) {
            Image(nsImage: Self.picture).resizable().frame(width: w, height: w * 0.6).overlay(Color.black.opacity(0.75 * (1 - level)))
                .overlay { Text(level.percent).monospacedDigit().face(.poster(64)).foregroundStyle(.white) }
                .clipShape(shape).overlay(shape.strokeBorder(Color(.sRGB, red: 0.06, green: 0.01, blue: 0.12), lineWidth: 8 * k))
            Rectangle().fill(Theme.raised).frame(width: w * 0.2, height: w * 0.09)
            Capsule().fill(Theme.raised).frame(width: w * 0.42, height: 8 * k)
        }
        .frame(maxWidth: .infinity).accessibilityHidden(true)
    }
}
