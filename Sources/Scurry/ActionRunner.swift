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
    /// Clicks one of the mouse's own buttons.
    private let clickButton: @Sendable (Int) -> Void

    init(clickButton: @escaping @Sendable (Int) -> Void) {
        self.clickButton = clickButton
        macros = MacroPlayer { [weak self] in self?.enqueue($0) }
    }

    func run(_ action: Action, button: Int, trigger: Trigger) {
        if !macros.handle(action, button: button, trigger: trigger) { enqueue(action) }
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
        case .snap(let p): WindowSnapper.snap(p)
        case .openApp(let path):
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
        case .shortcut(let name): runShortcut(name)
        }
    }

    private func runShortcut(_ name: String) {
        guard !name.isEmpty, !name.hasPrefix("-") else { return }
        // Arguments go straight to the program; no shell is involved.
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = ["run", name]
        try? p.run()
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
            case .mouseButtons: clickButton(a == .back ? 3 : 4)
            case .keys(let back, let forward): press(a == .back ? back : forward)
            case .none: break
            }
        case .volumeUp: media(0)
        case .volumeDown: media(1)
        case .mute: media(7)
        case .playPause: media(16)
        case .nextTrack: media(17)
        case .previousTrack: media(18)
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
    static func snap(_ position: SnapPosition) {
        let screens: [CGRect] = DispatchQueue.main.sync {
            guard let primary = NSScreen.screens.first else { return [] }
            return NSScreen.screens.map { SnapGeometry.flip($0.visibleFrame, primaryHeight: primary.frame.height) }
        }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        // For Scurry's own window these calls run right here instead of in another app, and AppKit needs the main thread.
        if pid == getpid() { DispatchQueue.main.sync { move(pid, position, screens) } } else { move(pid, position, screens) }
    }

    private static func move(_ pid: pid_t, _ position: SnapPosition, _ screens: [CGRect]) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return }
        let window = ref as! AXUIElement
        AXUIElementSetMessagingTimeout(window, 0.5)

        var origin = CGPoint.zero, size = CGSize.zero
        guard read(window, kAXPositionAttribute, .cgPoint, &origin), read(window, kAXSizeAttribute, .cgSize, &size),
              var target = SnapGeometry.frame(position, window: CGRect(origin: origin, size: size), screens: screens) else { return }
        // Size, move, size: the first resize can be limited by the screen the window is leaving.
        write(window, kAXSizeAttribute, .cgSize, &target.size)
        write(window, kAXPositionAttribute, .cgPoint, &target.origin)
        write(window, kAXSizeAttribute, .cgSize, &target.size)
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
