import AppKit
import ScurryCore
import SwiftUI

/// Looks after key changes and shortcuts for keyboards. It hears only about the shortcuts it asked macOS for.
@MainActor final class KeyboardController: ObservableObject {
    @Published private(set) var keyboards: [ConnectedKeyboard] = []
    /// Keyboards macOS wouldn't change.
    @Published private(set) var refused = Set<KeyboardID>()
    /// Shortcuts macOS wouldn't give Scurry, because something else has them.
    @Published private(set) var unavailable = Set<UUID>()
    @Published private(set) var otherApps: [String] = []
    /// Set while Scurry waits for a yes to the new keys.
    @Published private(set) var check: Check?
    struct Check: Equatable { var old: KeyboardConfig, seconds: Int }
    static let checkTime = 10

    private unowned let model: AppModel
    private let swaps = KeyboardSwaps()
    private let run: (Action, Int, Trigger) -> Void
    /// Types text, then goes back a number of characters.
    private let insert: (String, Int) -> Void
    private var watcher: DeviceWatcher?
    private var asked: [UInt32] = [], askedFor: [KeyShortcut]?, layerKey: UInt32?, layerKeys: [UInt32] = []
    private var repeating: Task<Void, Never>?, holding: Task<Void, Never>?, layerWatch: Task<Void, Never>?, checking: Task<Void, Never>?
    private let card = KeyCard()
    private var recent: [TimeInterval] = []
    /// How many recorders are open. A shortcut must reach them instead of running.
    private var recorders = 0
    private var front: String?
    private var judge = TapJudge()
    /// A shortcut being held, to see whether it's a long press.
    private var pressing: (id: UUID, wait: Task<Void, Never>, isHeld: Bool)?
    private var secondKeys: [UInt32] = [], secondWait: Task<Void, Never>?
    private let languages = InputSources()

    init(model: AppModel, run: @escaping (Action, Int, Trigger) -> Void, insert: @escaping (String, Int) -> Void) { self.model = model; self.run = run; self.insert = insert }

    private var config: KeyboardConfig { model.config.keyboard }
    private var isActive: Bool { config.isOn && !model.isPaused }
    /// Shortcuts do nothing useful without Scurry's permission.
    private var canAct: Bool { isActive && model.hasPermission && recorders == 0 && !model.showsGuide }

    func start() {
        watcher = DeviceWatcher(keyboards: true) { [weak self] in self?.letGo(); self?.look() }
        front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        look()
    }
    func shutDown() {
        // An unanswered question counts as no.
        if let check { model.config.keyboard = check.old; self.check = nil }
        checking?.cancel(); letGo(); drop(); swaps.apply { _ in [] }
    }

    /// Finds the keyboards, and makes sure each has its keys.
    func look() {
        let now = swaps.connected()
        if now != keyboards {
            if isActive { languages.changed(from: keyboards.map(\.keyboard), to: now.map(\.keyboard), config) }
            keyboards = now
        }
        applySwaps()
        refresh()
    }
    private func applySwaps() {
        let c = config, on = isActive, taken = otherApps.contains(OtherApps.takesKeyboards)
        let no = swaps.apply { on && !taken ? c.swaps(for: $0) : [] }
        if no != refused { refused = no }
    }
    func settingsChanged() { applySwaps(); refresh() }
    func appChanged(_ id: String?) { if id != front { front = id; letGo(); refresh() } }
    func otherAppsChanged(_ apps: [String]) { if apps != otherApps { otherApps = apps; settingsChanged() } }
    /// Changes from System Settings or another app, on top of Scurry's.
    func alsoChanged(_ k: KeyboardID) -> Bool {
        let key = "com.apple.keyboard.modifiermapping.\(k.vendor)-\(k.product)-0" as CFString
        let mac = CFPreferencesCopyValue(key, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) as? [[String: Any]] ?? []
        return !swaps.others(on: k).isEmpty || mac.contains { ($0["HIDKeyboardModifierMappingSrc"] as? NSNumber) != ($0["HIDKeyboardModifierMappingDst"] as? NSNumber) }
    }

    // MARK: Changing keys

    /// Changes one keyboard's settings. Returns a reason if it would leave the keyboard without a key people need.
    func change(_ k: ConnectedKeyboard, _ edit: (inout KeyboardSettings) -> Void) -> String? {
        let old = config
        var new = old
        edit(&new[k.keyboard, k.name])
        let before = old[k.keyboard, k.name].all, after = new[k.keyboard, k.name].all
        let missing = KeySafety.missing(after: after)
        guard missing.isEmpty else { return L("\(k.name) would be left without \(missing.formatted(.list(type: .and))). Give another key that job first.") }
        model.config.keyboard = new
        if KeySafety.isRisky(after.filter { !before.contains($0) && !Self.isAltSwap($0) }) { ask(old) }
        return nil
    }
    /// Command and Option trading places is what most people come for, and both are still there.
    private static func isAltSwap(_ s: KeySwap) -> Bool {
        let keys: Set<Key> = [.command, .option, .rightCommand, .rightOption]
        return keys.contains(s.from) && (keys.contains(s.to) || s.to == .spare)
    }
    /// Goes back by itself unless someone says yes, as macOS does for screen sizes.
    func ask(_ old: KeyboardConfig) {
        check = Check(old: check?.old ?? old, seconds: Self.checkTime)
        checking?.cancel()
        checking = Task {
            while let c = check, c.seconds > 0 {
                guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
                check?.seconds -= 1
            }
            answer(keep: false)
        }
    }
    func answer(keep: Bool) {
        guard let c = check else { return }
        check = nil; checking?.cancel()
        if !keep { withAnimation(.smooth) { model.config.keyboard = c.old } }
    }
    /// Puts every key on every keyboard back.
    func reset() {
        if check != nil { check = nil; checking?.cancel() }
        withAnimation(.smooth) { model.config.keyboard.keyboards = [] }
    }

    // MARK: Shortcuts

    func recorder(isOpen: Bool) { recorders += isOpen ? 1 : -1; refresh() }

    private func drop() {
        asked.forEach(Hotkeys.shared.remove); asked = []; askedFor = nil
        if let layerKey { Hotkeys.shared.remove(layerKey) }
        layerKey = nil
    }
    private func refresh() {
        let off = front.map { id in model.config.appProfiles.first { $0.bundleID == id }?.isOff == true } ?? false
        let on = canAct && !off
        let want = on ? config.active(in: front) : []
        let quits = on && config.holdToQuit && front != nil && front != Bundle.main.bundleIdentifier && front != "com.apple.finder"
        let starter = on ? config.activeStarter.map { KeyShortcut($0, .disabled, bundleID: "") } : nil
        let signature = want + (quits ? [Self.quit] : []) + (starter.map { [KeyShortcut($0.combo, $0.action)] } ?? [])
        // Their identifiers are new each time, so compare what matters.
        if signature.map(\.meaning) != askedFor?.map(\.meaning) {
            closeSecond(); repeating?.cancel(); repeating = nil
            asked.forEach(Hotkeys.shared.remove); asked = []; askedFor = signature
            var no = Set<UUID>()
            for s in want {
                if s.action.presses(s.combo.plain) || s.combo.plain == starter?.combo.plain { no.insert(s.id); continue }
                if let id = Hotkeys.shared.add(s.combo.plain, { [weak self] in self?.pressed(s, $0) }) { asked.append(id) } else { no.insert(s.id) }
            }
            if quits, let id = Hotkeys.shared.add(Self.quit.combo.plain, { [weak self] in self?.quitKey($0) }) { asked.append(id) }
            if let starter, let id = Hotkeys.shared.add(starter.combo.plain, { [weak self] in if $0 { self?.openSecond() } }) { asked.append(id) }
            if no != unavailable { unavailable = no }
        }
        if on, config.usesLayer, layerKey == nil { layerKey = Hotkeys.shared.add(KeyStroke(keyCode: 79)) { [weak self] in $0 ? self?.openLayer() : self?.closeLayer() } }
        else if !(on && config.usesLayer), let id = layerKey { Hotkeys.shared.remove(id); layerKey = nil; letGo() }
    }

    private func pressed(_ s: KeyShortcut, _ isDown: Bool) {
        repeating?.cancel(); repeating = nil
        if let held = s.held {
            guard isDown else {
                // Let go early: the ordinary action, and only now, because a long press might still have come.
                if let p = pressing, p.id == s.id { pressing = nil; p.wait.cancel(); if !p.isHeld { perform(s.action) } }
                return
            }
            pressing?.wait.cancel()
            pressing = (s.id, Task {
                guard (try? await Task.sleep(for: .seconds(LongPress.time))) != nil, pressing?.id == s.id else { return }
                pressing?.isHeld = true
                perform(held)
            }, false)
            return
        }
        guard isDown else { return }
        perform(s.action)
        guard s.action.repeatsOnKeys else { return }
        // macOS says when a shortcut goes down and comes up, but not that it's being held.
        repeating = Task {
            guard (try? await Task.sleep(for: .seconds(max(NSEvent.keyRepeatDelay, 0.15)))) != nil else { return }
            while !Task.isCancelled, CGEventSource.keyState(.hidSystemState, key: s.combo.keyCode) {
                perform(s.action, again: true)
                guard (try? await Task.sleep(for: .seconds(max(NSEvent.keyRepeatInterval, 0.03)))) != nil else { return }
            }
        }
    }
    private func perform(_ a: Action, again: Bool = false) {
        // A shortcut that sets another one off could go round for ever.
        let now = ProcessInfo.processInfo.systemUptime
        recent = recent.filter { now - $0 < 1 }
        if !again { guard recent.count < 20 else { return }; recent.append(now) }
        if case .openApp(let path, let id) = a, let app = NSWorkspace.shared.frontmostApplication, let url = app.bundleURL, app.bundleIdentifier == id || url.path == path { app.hide(); return }
        run(a, -2, .click)
    }

    // MARK: Layer

    private func openLayer() {
        guard layerKeys.isEmpty else { return }
        closeSecond()
        judge.down(at: ProcessInfo.processInfo.systemUptime)
        for s in config.layerShortcuts where s.action != .disabled && s.action != .passThrough {
            if let id = Hotkeys.shared.add(s.combo.plain, { [weak self] in self?.judge.used(); self?.holding?.cancel(); self?.card.hide(); self?.pressed(s, $0) }) { layerKeys.append(id) }
        }
        holding = Task {
            guard config.showsGuide, (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
            card.show(KeyGuideCard(config: config, front: front), zoom: model.textSize.rawValue)
        }
        // Letters must never stay taken. If the message that the key came up gets lost, this notices.
        layerWatch = Task {
            while (try? await Task.sleep(for: .milliseconds(250))) != nil { if !CGEventSource.keyState(.hidSystemState, key: 79) { letGo(); return } }
        }
    }
    /// The key really came up. Anything else that ends the layer isn't a tap.
    private func closeLayer() {
        let isTap = judge.up(at: ProcessInfo.processInfo.systemUptime)
        letGo()
        if isTap, canAct, let a = config.tapped { perform(a) }
    }
    /// Gives every layer key back.
    func letGo() {
        judge.forget(); closeSecond()
        pressing?.wait.cancel(); pressing = nil
        layerKeys.forEach(Hotkeys.shared.remove); layerKeys = []
        layerWatch?.cancel(); holding?.cancel(); repeating?.cancel(); repeating = nil
        card.hide()
    }

    // MARK: Two presses

    /// Waits for the second press. The letters go back to typing after a moment, whatever happens.
    private func openSecond() {
        closeSecond()
        letGo()
        let keys = config.sequenceKeys
        for s in keys { if let id = Hotkeys.shared.add(KeyStroke(keyCode: s.combo.keyCode), { [weak self] in if $0 { self?.closeSecond(); self?.perform(s.action) } }) { secondKeys.append(id) } }
        guard !secondKeys.isEmpty else { return }
        if let id = Hotkeys.shared.add(KeyStroke(keyCode: 53), { [weak self] in if $0 { self?.closeSecond() } }) { secondKeys.append(id) }
        card.show(SecondPressCard(keys: keys), zoom: model.textSize.rawValue)
        secondWait = Task {
            guard (try? await Task.sleep(for: .seconds(KeyboardConfig.sequenceTime))) != nil else { return }
            closeSecond()
        }
    }
    private func closeSecond() {
        secondWait?.cancel(); secondWait = nil
        guard !secondKeys.isEmpty else { return }
        secondKeys.forEach(Hotkeys.shared.remove); secondKeys = []
        card.hide()
    }

    // MARK: Snippets

    private let snippetMenu = SnippetMenu()
    func showSnippets() {
        let all = config.snippets
        letGo()
        snippetMenu.show(all) { [weak self] s in self?.put(s) } manage: { [weak self] in self?.model.openPage(.snippets) }
    }
    private func put(_ s: Snippet) {
        let now = Date(), clip = s.usesClipboard ? NSPasteboard.general.string(forType: .string) ?? "" : ""
        let (text, back) = s.filled(date: now.formatted(date: .long, time: .omitted), time: now.formatted(date: .omitted, time: .shortened), clipboard: clip)
        insert(text, back)
    }

    // MARK: Language

    func setInputSource(_ id: String?, _ k: ConnectedKeyboard) {
        model.config.keyboard[k.keyboard, k.name].inputSource = id
        if let id { languages.use(id, for: k.keyboard) }
    }

    // MARK: Hold to quit

    private static let quit = KeyShortcut(KeyCombo(keyCode: 12, modifiers: KeyModifier.command, label: "⌘Q"), .system(.quitApp))
    static let quitTime = 1.0
    private func quitKey(_ isDown: Bool) {
        holding?.cancel()
        guard isDown, let app = NSWorkspace.shared.frontmostApplication else { card.hide(after: 0.5); return }
        card.show(QuitCard(name: app.localizedName ?? L("this app"), seconds: Self.quitTime), zoom: model.textSize.rawValue)
        holding = Task {
            guard (try? await Task.sleep(for: .seconds(Self.quitTime))) != nil else { return }
            card.hide()
            // Asks politely, so the app can offer to save.
            if !app.isTerminated { app.terminate() }
        }
    }
}

extension Action {
    /// Whether holding the key does it again and again, as ordinary keys do.
    var repeatsOnKeys: Bool {
        switch self {
        case .key(let k): (123...126).contains(k.keyCode) || k.keyCode == 51 || k.keyCode == 117
        case .system(.volumeUp), .system(.volumeDown), .system(.brightnessUp), .system(.brightnessDown), .system(.contrastUp), .system(.contrastDown), .system(.zoomIn), .system(.zoomOut), .system(.undo), .system(.redo): true
        default: false
        }
    }
}

/// A small window in the middle of the screen that never takes clicks or keys.
@MainActor final class KeyCard {
    private var panel: NSPanel?, hiding: Task<Void, Never>?
    func show<V: View>(_ view: V, zoom: CGFloat) {
        hide(animated: false)
        let host = NSHostingView(rootView: view.environment(\.uiScale, UIScale(zoom: zoom))), size = host.fittingSize
        let pointer = NSEvent.mouseLocation
        let area = (NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let p = NSPanel(contentRect: CGRect(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(), width: size.width, height: size.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.ignoresMouseEvents = true; p.level = .statusBar; p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        p.contentView = host; p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.14; p.animator().alphaValue = 1 }
        panel = p
    }
    func hide(after delay: Double) {
        hiding?.cancel()
        hiding = Task { if (try? await Task.sleep(for: .seconds(delay))) != nil { hide() } }
    }
    func hide(animated: Bool = true) {
        hiding?.cancel()
        guard let p = panel else { return }
        panel = nil
        guard animated else { p.orderOut(nil); p.contentView = nil; return }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.12; p.animator().alphaValue = 0 }, completionHandler: { MainActor.assumeIsolated { p.orderOut(nil); p.contentView = nil } })
    }
}

/// The background that Scurry's small floating cards share.
extension View {
    func floatingCard(_ k: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28 * k, style: .continuous)
        return foregroundStyle(.ink).background {
            ZStack { Theme.base; RadialGradient(colors: [Theme.accent.opacity(0.35), .clear], center: .topTrailing, startRadius: 0, endRadius: 300 * k) }
                .clipShape(shape).shadow(color: .black.opacity(0.4), radius: 14, y: 6)
        }.overlay(shape.strokeBorder(Theme.line)).padding(28).fixedSize()
    }
}

struct QuitCard: View {
    var name: String, seconds: Double
    @Local var isFull = false
    @Environment(\.uiScale) private var scale
    var body: some View {
        let k = scale.layout
        VStack(spacing: 14 * k) {
            ZStack {
                Circle().stroke(Theme.raised, lineWidth: 5 * k)
                Circle().trim(from: 0, to: isFull ? 1 : 0).stroke(Theme.accent, style: StrokeStyle(lineWidth: 5 * k, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("⌘Q").face(.system(size: 20, weight: .bold))
            }.sized(width: 72, height: 72)
            Text("Keep holding to quit \(name)").face(.headline)
        }
        .padding(24 * k).floatingCard(k)
        .onAppear { withAnimation(.linear(duration: seconds)) { isFull = true } }
    }
}

/// What the keyboard can do just now.
struct KeyGuideCard: View {
    var config: KeyboardConfig, front: String?
    @Environment(\.uiScale) private var scale
    var body: some View {
        let k = scale.layout
        let layer = config.layer.sorted { $0.combo.label < $1.combo.label }.map { (Key.at($0.combo.keyCode)?.name ?? $0.combo.label, $0.action) }
        let other = config.active(in: front).filter { !["Home", "End"].contains($0.combo.label) && !$0.combo.label.hasSuffix("Home") }.map { ($0.combo.label, $0.action) }
        HStack(alignment: .top, spacing: 28 * k) {
            VStack(alignment: .leading, spacing: 9 * k) {
                Text("While you hold this key").face(.headline)
                if config.layerArrows { row("H J K L", L("Arrow keys"), "arrowkeys") }
                ForEach(Array(layer.prefix(12).enumerated()), id: \.offset) { row($1.0, $1.1.title, $1.1.symbol) }
                if layer.isEmpty, !config.layerArrows { Text("Nothing is set yet.").foregroundStyle(Color.secondaryText) }
            }.sized(width: 250)
            if !other.isEmpty {
                VStack(alignment: .leading, spacing: 9 * k) {
                    Text("Any time").face(.headline)
                    ForEach(Array(other.prefix(13).enumerated()), id: \.offset) { row($1.0, $1.1.title, $1.1.symbol) }
                }.sized(width: 270)
            }
        }.face(.body).padding(24 * k).floatingCard(k)
    }
    private func row(_ keys: String, _ title: String, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            KeyCap(text: keys)
            Text(title).lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

/// The choices for the second press.
struct SecondPressCard: View {
    var keys: [KeyShortcut]
    @Environment(\.uiScale) private var scale
    var body: some View {
        let k = scale.layout
        VStack(alignment: .leading, spacing: 9 * k) {
            Text("Now press").face(.headline)
            ForEach(keys.prefix(14)) { s in
                HStack(spacing: 10) { KeyCap(text: Key.at(s.combo.keyCode)?.name ?? s.combo.label); Text(s.action.title).lineLimit(1); Spacer(minLength: 0) }
            }
            Text("Escape cancels").face(.callout).foregroundStyle(Color.secondaryText)
        }.sized(width: 270).face(.body).padding(24 * k).floatingCard(k)
    }
}

/// A key, drawn small.
struct KeyCap: View {
    var text: String
    @Environment(\.uiScale) private var scale
    var body: some View {
        Text(text).face(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize()
            .padding(.horizontal, 8 * scale.text).frame(minWidth: 28 * scale.text, minHeight: 24 * scale.text)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 7 * scale.text, style: .continuous))
    }
}

private extension KeyShortcut {
    /// Everything but the identifier.
    var meaning: [AnyHashable] { [combo, action, held as AnyHashable, bundleID as AnyHashable] }
}
