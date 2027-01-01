import AppKit
import ApplicationServices
import ScurryCore

/// Carries out actions away from the input thread, one at a time. Macros wait on their own, so they never hold up the rest.
final class ActionRunner: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Scurry actions", qos: .userInteractive)
    private let lock = NSLock()
    private var generation = 0
    private let source = CGEventSource(stateID: .hidSystemState)
    private let keyboard = KeyboardFinder()
    private var macros: MacroPlayer!
    private var snapsPointed = false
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

    /// Snap the window under the pointer instead of the one in front.
    func setSnapsUnderPointer(_ on: Bool) { lock.withLock { snapsPointed = on } }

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
        case .snap(let p): WindowSnapper.snap(p, underPointer: lock.withLock { snapsPointed })
        case .openApp(let path):
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
        case .shortcut(let name): runShortcut(name)
        }
    }

    private func runShortcut(_ name: String) {
        guard !name.isEmpty, !name.hasPrefix("-") else { return }
        // Arguments go straight to the program; no shell is involved.
        Self.launch("/usr/bin/shortcuts", ["run", name])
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

    /// Apps on macOS 26 and later, Launchpad before that.
    private func openLauncher() {
        for id in ["com.apple.apps.launcher", "com.apple.launchpad.launcher"] {
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { NSWorkspace.shared.openApplication(at: app, configuration: .init()); return }
        }
    }

    private func press(_ key: UInt16, _ modifiers: CGEventFlags) {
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
        // A moment later, or letting go of the button would wake it again.
        case .sleepDisplay: queue.asyncAfter(deadline: .now() + 0.8) { Self.launch("/usr/bin/pmset", ["displaysleepnow"]) }
        default: break
        }
    }

    private func media(_ key: Int) {
        for state in [0xA, 0xB] {
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: (key << 16) | (state << 8), data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}

enum WindowSnapper {
    /// Call off the main thread: a frozen app can take up to the timeout to answer.
    static func snap(_ position: SnapPosition, underPointer: Bool) {
        let screens: [CGRect] = DispatchQueue.main.sync {
            guard let primary = NSScreen.screens.first else { return [] }
            return NSScreen.screens.map { SnapGeometry.flip($0.visibleFrame, primaryHeight: primary.frame.height) }
        }
        if underPointer, withPointedWindow({ move($0, position, screens) }) { return }
        withFrontWindow { move($0, position, screens) }
    }

    /// False if the pointer isn't over a window.
    private static func withPointedWindow(_ body: (AXUIElement) -> Void) -> Bool {
        guard let point = CGEvent(source: nil)?.location, let spot = WindowSpot.at(point, in: WindowLocator.windows()) else { return false }
        within(spot.pid) { app in
            var ref: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &ref) == .success, let all = ref as? [AXUIElement] else { return }
            let windows = all.compactMap { w in AXUIElementSetMessagingTimeout(w, 0.5); return frame(w).map { (w, $0) } }
            // A sheet or toolbar can be a window of its own, and belongs to the one around it.
            let found = windows.first { $0.1.insetBy(dx: -2, dy: -2).contains(spot.frame) && spot.frame.insetBy(dx: -2, dy: -2).contains($0.1) }
                ?? windows.first { $0.1.contains(point) }
            if let found { body(found.0) }
        }
        return true
    }

    /// The same as its red button. Call off the main thread.
    static func close() {
        withFrontWindow { window in
            if let button = element(window, kAXCloseButtonAttribute) { AXUIElementPerformAction(button, kAXPressAction as CFString) }
        }
    }
    /// The same as its yellow button. Call off the main thread.
    static func minimize() {
        withFrontWindow { _ = AXUIElementSetAttributeValue($0, kAXMinimizedAttribute as CFString, kCFBooleanTrue) }
    }

    private static func withFrontWindow(_ body: (AXUIElement) -> Void) {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        within(pid) { app in
            guard let window = element(app, kAXFocusedWindowAttribute) else { return }
            AXUIElementSetMessagingTimeout(window, 0.5)
            body(window)
        }
    }

    private static func within(_ pid: pid_t, _ body: (AXUIElement) -> Void) {
        func run() {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            body(app)
        }
        // For Scurry's own window these calls run right here instead of in another app, and AppKit needs the main thread.
        if pid == getpid() { DispatchQueue.main.sync { run() } } else { run() }
    }

    private static func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, name as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        return (ref as! AXUIElement)
    }

    private static func move(_ window: AXUIElement, _ position: SnapPosition, _ screens: [CGRect]) {
        guard let now = frame(window), var target = SnapGeometry.frame(position, window: now, screens: screens) else { return }
        // Size, move, size: the first resize can be limited by the screen the window is leaving.
        write(window, kAXSizeAttribute, .cgSize, &target.size)
        write(window, kAXPositionAttribute, .cgPoint, &target.origin)
        write(window, kAXSizeAttribute, .cgSize, &target.size)
    }

    private static func frame(_ window: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard read(window, kAXPositionAttribute, .cgPoint, &origin), read(window, kAXSizeAttribute, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func read<T: BitwiseCopyable>(_ w: AXUIElement, _ name: String, _ type: AXValueType, _ out: inout T) -> Bool {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(w, name as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXValueGetTypeID() else { return false }
        return AXValueGetValue(ref as! AXValue, type, &out)
    }

    private static func write<T: BitwiseCopyable>(_ w: AXUIElement, _ name: String, _ type: AXValueType, _ value: inout T) {
        if let v = AXValueCreate(type, &value) { AXUIElementSetAttributeValue(w, name as CFString, v) }
    }
}
