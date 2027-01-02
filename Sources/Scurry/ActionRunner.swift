import AppKit
import ScurryCore

/// Carries out actions away from the input thread, one at a time. Macros wait on their own, so they never hold up the rest.
final class ActionRunner: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Scurry actions", qos: .userInteractive)
    private let lock = NSLock()
    private var generation = 0
    private let source = CGEventSource(stateID: .hidSystemState)
    private let keyboard = KeyboardFinder()
    private var macros: MacroPlayer!
    private var snapping = WindowSnapper.Options()
    /// Asked first about brightness, sound and everything else a monitor can do. False means macOS should do it.
    var onDisplay: (@Sendable (SystemAction) -> Bool)?
    /// Opens the list of snippets. Called on the main thread.
    var onSnippets: (@MainActor @Sendable () -> Void)?
    /// Clicks one of the mouse's own buttons, with other keys than those held if given.
    private let clickButton: @Sendable (Int, CGEventFlags?) -> Void

    init(clickButton: @escaping @Sendable (Int, CGEventFlags?) -> Void) {
        self.clickButton = clickButton
        macros = MacroPlayer { [weak self] in self?.enqueue($0) }
    }

    func run(_ action: Action, button: Int, trigger: Trigger) {
        if !macros.handle(action, button: button, trigger: trigger) { enqueue(action) }
    }

    /// Without a button, so it can't stop a macro.
    func run(_ action: SystemAction) { enqueue(.system(action)) }

    func setSnapping(_ o: WindowSnapper.Options) { lock.withLock { snapping = o } }

    /// Works out where a window would go, for showing first. nil means it has nowhere to go.
    func aim(_ position: SnapPosition?, show: @escaping @MainActor (CGRect?) -> Void) {
        // On the same queue, so an outline never appears after the snap it belongs to.
        queue.async { [self] in
            let frame = position.flatMap { WindowSnapper.target($0, lock.withLock { snapping }) }
            DispatchQueue.main.async { show(frame) }
        }
    }

    /// Stops running macros and anything still queued.
    func cancelAll() {
        macros.stopAll()
        lock.withLock { generation += 1 }
    }

    private func enqueue(_ action: Action) {
        let g = lock.withLock { generation }
        queue.async { [self] in if lock.withLock({ generation == g }) { execute(action) } }
    }

    private func execute(_ action: Action) {
        switch action {
        case .disabled, .passThrough, .macro: break
        case .key(let k): press(k.keyCode, CGEventFlags(rawValue: k.modifiers))
        case .system(let a): system(a)
        case .snap(let p): WindowSnapper.snap(p, lock.withLock { snapping })
        case .openApp(let path, let id): Opener.openApp(path, id)
        case .openFile(let path): Opener.openFile(path)
        case .openWebsite(let address): Opener.openWebsite(address)
        case .typeText(let text): type(text)
        case .shortcut(let name): Shortcuts.run(name)
        }
    }

    /// Types text and moves back, for a snippet with a place for the cursor.
    func insert(_ text: String, back: Int) {
        // A moment, so the menu it came from is gone and the app has its keyboard back.
        queue.asyncAfter(deadline: .now() + 0.12) { [self] in
            type(text)
            for _ in 0..<min(max(back, 0), Typing.limit) { press(123, []); usleep(1500) }
        }
    }

    private func type(_ text: String) {
        let g = lock.withLock { generation }
        for piece in Typing.pieces(text) {
            guard lock.withLock({ generation == g }) else { return }
            switch piece {
            case .key(let k): press(k, [])
            case .text(let t):
                let units = Array(t.utf16)
                for down in [true, false] {
                    let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
                    e?.flags = []
                    e?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                    e?.post(tap: .cghidEventTap)
                }
            }
            // Some apps drop text that arrives all at once.
            usleep(4000)
        }
    }

    private static func launch(_ path: String, _ arguments: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        try? p.run()
    }

    /// Command-Tab, with Command really pressed and let go, because the app switcher waits for that.
    private func switchBack() {
        for (key, down, flags) in [(55, true, .maskCommand), (48, true, .maskCommand), (48, false, .maskCommand), (55, false, [])] as [(UInt16, Bool, CGEventFlags)] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    private var isSwitching = false
    /// One step in the app switcher, which stays open until `endSwitchingApps`.
    func switchApps(forward: Bool) {
        queue.async { [self] in
            func post(_ key: UInt16, _ down: Bool, _ flags: CGEventFlags) { let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down); e?.flags = flags; e?.post(tap: .cghidEventTap) }
            if !isSwitching { isSwitching = true; post(55, true, .maskCommand) }
            let flags: CGEventFlags = forward ? .maskCommand : [.maskCommand, .maskShift]
            post(48, true, flags); post(48, false, flags)
        }
    }
    func endSwitchingApps() {
        queue.async { [self] in
            guard isSwitching else { return }
            isSwitching = false
            CGEvent(keyboardEventSource: source, virtualKey: 55, keyDown: false).map { $0.flags = []; $0.post(tap: .cghidEventTap) }
        }
    }
    /// Snaps the window under the pointer, whatever the usual choice is.
    func snapPointed(_ p: SnapPosition) {
        queue.async { [self] in var o = lock.withLock { snapping }; o.underPointer = true; WindowSnapper.snap(p, o) }
    }

    /// Apps on macOS 26 and later, Launchpad before that.
    private func openLauncher() {
        for id in ["com.apple.apps.launcher", "com.apple.launchpad.launcher"] {
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { NSWorkspace.shared.openApplication(at: app, configuration: .init()); return }
        }
    }

    private func press(_ key: UInt16, _ modifiers: CGEventFlags) {
        // Pressing Caps Lock this way does nothing, so turn it on or off.
        if key == 57 { CapsLock.toggle(); return }
        var flags = modifiers
        if (123...126).contains(key) { flags.formUnion([.maskSecondaryFn, .maskNumericPad]) }
        if key == 103 { flags.insert(.maskSecondaryFn) }
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    private func press(_ shortcut: Shortcut) {
        // Without a key for it, pressing nothing is safer than pressing something else.
        if let k = keyboard.stroke(for: shortcut) { press(k.keyCode, CGEventFlags(rawValue: k.modifiers)) }
    }

    /// Read each time, so a change in System Settings counts at once.
    private static func savedShortcuts() -> [String: Any] {
        let domain = "com.apple.symbolichotkeys" as CFString
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, domain) as? [String: Any] ?? [:]
    }

    private func unavailable(_ a: SystemAction) {
        // Mission Control is also an app, so it doesn't need its shortcut.
        if a == .missionControl, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.exposelauncher") {
            NSWorkspace.shared.openApplication(at: app, configuration: .init()); return
        }
        DispatchQueue.main.async { ShortcutAlert.show(a) }
    }

    private func system(_ a: SystemAction) {
        if onDisplay?(a) == true { return }
        switch SystemShortcuts.state(of: a, saved: Self.savedShortcuts()) {
        case .on(let shortcut): press(shortcut); return
        case .unavailable: unavailable(a); return
        case nil: break
        }
        if let shortcut = a.shortcut { press(shortcut); return }
        switch a {
        case .back, .forward:
            switch Navigation.style(for: NSWorkspace.shared.frontmostApplication?.bundleIdentifier) {
            case .mouseButtons: clickButton(a == .back ? 3 : 4, [])
            case .keys(let back, let forward): press(a == .back ? back : forward)
            case .none: break
            }
        case .volumeUp: media(0)
        case .volumeDown: media(1)
        case .mute: media(7)
        case .playPause: media(16)
        case .nextTrack: media(17)
        case .previousTrack: media(18)
        case .brightnessUp: media(2)
        case .brightnessDown: media(3)
        case .middleClick: clickButton(2, nil)
        case .button4Click: clickButton(3, nil)
        case .button5Click: clickButton(4, nil)
        case .closeWindow: WindowSnapper.close()
        case .minimize: WindowSnapper.minimize()
        case .hideApp: NSWorkspace.shared.frontmostApplication?.hide()
        case .quitApp:
            // Asks politely, so the app can offer to save. Finder is always open.
            if let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier != "com.apple.finder" { app.terminate() }
        case .previousApp: switchBack()
        case .appLauncher: openLauncher()
        case .smartZoom: smartZoom()
        case .snippets: if let onSnippets { DispatchQueue.main.async { MainActor.assumeIsolated { onSnippets() } } }
        // A moment later, or letting go of the button would wake it again.
        case .sleepDisplay: queue.asyncAfter(deadline: .now() + 0.8) { Self.launch("/usr/bin/pmset", ["displaysleepnow"]) }
        default: break
        }
    }

    /// What two taps with two fingers send: zoom to what's under the pointer, or back.
    private func smartZoom() {
        guard let e = CGEvent(source: source), let type = CGEventType(rawValue: 29), let kind = CGEventField(rawValue: 110) else { return }
        e.type = type
        // Not in Apple's headers: 22 is the gesture that zooms in and out again.
        e.setIntegerValueField(kind, value: 22)
        if let here = CGEvent(source: nil)?.location { e.location = here }
        e.post(tap: .cgSessionEventTap)
    }

    private func media(_ key: Int) {
        for state in [0xA, 0xB] {
            let e = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: (key << 16) | (state << 8), data2: -1)?.cgEvent
            // So Scurry's own watch on these keys lets it through.
            e?.setIntegerValueField(.eventSourceUserData, value: InputEngine.ownEventMark)
            e?.post(tap: .cghidEventTap)
        }
    }
}
