import ScurryCore
import SwiftUI

/// Four short steps the first time Scurry opens. It fills the window, so there's one thing to do at a time.
struct GuideView: View {
    enum Step: Int, CaseIterable {
        case allow, press, feel, drag
        var word: String {
            switch self {
            case .allow: "Allow"
            case .press: "Press"
            case .feel: "Scroll"
            case .drag: "Drag"
            }
        }
    }

    @EnvironmentObject var model: AppModel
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
            progress.padding(.top, model.isFullScreen ? 24 : 40)
            HStack(alignment: .center, spacing: (scale.isCompact ? 20 : 40) * k) {
                VStack(alignment: .leading, spacing: (scale.isCompact ? 12 : 18) * k) {
                    Text(step.word).textCase(.uppercase).face(.poster(scale.isCompact ? 104 : 190)).lineLimit(1).minimumScaleFactor(0.6).sized(height: scale.isCompact ? 86 : 158)
                        .accessibilityAddTraits(.isHeader)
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
        .onChange(of: step) { _, s in listen(s) }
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
            text("Let Scurry change what your mouse does", model.hasPermission
                 ? "Scurry has the permission it needs."
                 : "macOS asks for this with any app that works with your mouse. Open the settings and turn on Scurry in the list. This page moves on by itself.")
            if model.hasPermission { Label("Allowed", systemImage: "checkmark.circle.fill").face(.title3.bold()) }
            else { Button("Open Accessibility settings", systemImage: "hand.raised.fill") { model.requestPermission() }.buttonStyle(PillButtonStyle(prominent: true)) }
            Text("Scurry ignores your typing and your left and right clicks, and never sends anything about you.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
        case .press:
            text("Press each extra button", "Point at this window and press the wheel, then any buttons on the side.")
            HStack(spacing: 8) {
                ForEach(Set([2] + (model.config.hasSideButtons ? [3, 4] : []) + found).sorted(), id: \.self) { n in
                    Label(buttonName(n), systemImage: found.contains(n) ? "checkmark" : "circle.dashed").contentTransition(.symbolEffect(.replace))
                        .face(.system(size: 14, weight: .bold)).fixedSize().padding(.horizontal, 14).padding(.vertical, 9)
                        .background(found.contains(n) ? Theme.fill : .white.opacity(0.1), in: Capsule())
                        .accessibilityLabel("\(buttonName(n)), \(found.contains(n) ? "found" : "not pressed yet")")
                }
            }
            Toggle("My mouse has side buttons", isOn: Binding(get: { model.config.hasSideButtons }, set: { on in withAnimation(.smooth) { model.config.setSideButtons(on) } }))
                .toggleStyle(TrailingSwitchStyle()).sized(width: 300)
        case .feel:
            let scrolling = Binding(get: { model.config.defaultProfile.scroll ?? ScrollSettings() }, set: { model.config.defaultProfile.scroll = $0 })
            let current = ScrollPreset.matching(scrolling.wrappedValue)
            text("Pick how scrolling feels", "Choose one, then try your wheel on the numbers.")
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
                text("Hold \(n == 2 ? "the wheel" : buttonName(n)) and drag", "Move the mouse left or right while you hold it down. This is practice, so nothing else on your Mac moves.")
            } else {
                text("Hold a button and drag", "You don't have any gestures yet. Add some on the Buttons page.")
            }
            HStack(spacing: 12) {
                Image(systemName: tried?.action.symbol ?? "hand.draw.fill").face(.system(size: 18, weight: .bold)).contentTransition(.symbolEffect(.replace))
                    .sized(width: 44, height: 44).background(tried == nil ? .white.opacity(0.12) : Theme.accent, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(tried?.action.title ?? (model.status == .active ? "Waiting for you to try" : "Scurry isn't on yet")).face(.system(size: 15, weight: .bold))
                    Text(tried.map { "You did: \($0.trigger.title.lowercased())" } ?? (model.status == .active ? "You can also skip this." : "Go back to the first step to allow it.")).foregroundStyle(Color.secondaryText)
                }
            }.accessibilityElement(children: .combine)
            Toggle("Open Scurry at login", isOn: Binding(get: { model.launchesAtLogin }, set: model.setLaunchAtLogin)).toggleStyle(TrailingSwitchStyle()).sized(width: 300)
        }
    }

    private func text(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).face(.system(size: 24, weight: .bold)).fixedSize(horizontal: false, vertical: true)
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
        }
    }

    // MARK: Moving around

    private var progress: some View {
        HStack(spacing: 8) {
            ForEach(Step.allCases, id: \.self) { s in
                Capsule().fill(s.rawValue <= step.rawValue ? Theme.accent : .white.opacity(0.2)).sized(width: s == step ? 56 : 28, height: 6)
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
        }.padding(.horizontal, 40 * scale.layout).padding(.bottom, 26 * scale.layout).padding(.top, 10)
    }
}
