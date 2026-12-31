import AppKit
import ApplicationServices
import ScurryCore

/// Carries out actions away from the input thread, one at a time.
final class ActionRunner: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Scurry actions", qos: .userInteractive)
    private let lock = NSLock()
    private var generation = 0
    private let source = CGEventSource(stateID: .hidSystemState)

    func run(_ action: Action) {
        let g = lock.withLock { generation }
        queue.async { [self] in execute(action, generation: g) }
    }

    /// Stops a running macro and anything still queued.
    func cancelAll() { lock.withLock { generation += 1 } }

    private func isCurrent(_ g: Int) -> Bool { lock.withLock { generation == g } }

    private func execute(_ action: Action, generation g: Int) {
        guard isCurrent(g) else { return }
        switch action {
        case .disabled: break
        case .key(let k): press(k.keyCode, CGEventFlags(rawValue: k.modifiers))
        case .system(let a): system(a)
        case .snap(let p): WindowSnapper.snap(p)
        case .openApp(let path):
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
        case .shortcut(let name): runShortcut(name)
        case .macro(let steps):
            for step in steps.prefix(50) {
                if case .macro = step.action { continue }
                guard isCurrent(g) else { return }
                execute(step.action, generation: g)
                usleep(UInt32(min(max(step.delayMs, 0), 10_000)) * 1000)
            }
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

    private func system(_ a: SystemAction) {
        switch a {
        case .back: press(33, .maskCommand)
        case .forward: press(30, .maskCommand)
        case .missionControl: press(126, .maskControl)
        case .appExpose: press(125, .maskControl)
        case .spaceLeft: press(123, .maskControl)
        case .spaceRight: press(124, .maskControl)
        case .showDesktop: press(103, [])
        case .spotlight: press(49, .maskCommand)
        case .copy: press(8, .maskCommand)
        case .paste: press(9, .maskCommand)
        case .undo: press(6, .maskCommand)
        case .newTab: press(17, .maskCommand)
        case .closeTab: press(13, .maskCommand)
        case .reopenTab: press(17, [.maskCommand, .maskShift])
        case .screenshot: press(23, [.maskCommand, .maskShift])
        case .lockScreen: press(12, [.maskCommand, .maskControl])
        case .volumeUp: media(0)
        case .volumeDown: media(1)
        case .mute: media(7)
        case .playPause: media(16)
        case .nextTrack: media(17)
        case .previousTrack: media(18)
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
