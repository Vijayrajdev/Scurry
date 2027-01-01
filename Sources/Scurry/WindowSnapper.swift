import AppKit
import ApplicationServices
import ScurryCore

/// Moves, closes and minimises windows. Call it on one queue, off the main thread: a frozen app can take up to the timeout to answer.
enum WindowSnapper {
    struct Options { var underPointer = false, cycles = true, gap: CGFloat = 0 }
    private struct Key: Hashable {
        var window: AXUIElement
        static func == (a: Key, b: Key) -> Bool { CFEqual(a.window, b.window) }
        func hash(into h: inout Hasher) { h.combine(CFHash(window)) }
    }
    /// Only used while snapping, one window at a time.
    private static var memory = SnapMemory<Key>()

    static func snap(_ position: SnapPosition, _ options: Options) {
        let screens = screens()
        withWindow(options) { app, window in
            guard let plan = plan(position, window, screens, options) else { return }
            let now = plan.now
            place(window, app, plan.target, screens, exact: position == .restore)
            if position == .restore { memory.forget(Key(window: window)) }
            else { memory.snapped(Key(window: window), from: now, to: frame(window) ?? plan.target, target: plan.target, position, step: plan.step) }
        }
    }

    /// Where a window would go, without moving it.
    static func target(_ position: SnapPosition, _ options: Options) -> CGRect? {
        let screens = screens()
        var result: CGRect?
        withWindow(options) { _, window in result = plan(position, window, screens, options)?.target }
        return result
    }

    private static func plan(_ p: SnapPosition, _ window: AXUIElement, _ screens: [CGRect], _ o: Options) -> (now: CGRect, target: CGRect, step: Int)? {
        // A full-screen window has a Space to itself, so it can't go anywhere.
        guard !flag(window, "AXFullScreen"), let now = frame(window) else { return nil }
        let key = Key(window: window)
        if p == .restore { return memory.original(key, frame: now).map { (now, $0, 0) } }
        let step = memory.step(p, window: key, frame: now, cycles: o.cycles)
        return SnapGeometry.frame(p, step: step, window: now, screens: screens, gap: o.gap).map { (now, $0, step) }
    }

    private static func place(_ window: AXUIElement, _ app: AXUIElement, _ target: CGRect, _ screens: [CGRect], exact: Bool) {
        // Some apps animate every change while this is on, and end up in the wrong place.
        let enhanced = "AXEnhancedUserInterface" as CFString, wasEnhanced = flag(app, enhanced as String)
        if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced, kCFBooleanFalse) }
        defer { if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced, kCFBooleanTrue) } }
        var origin = target.origin, size = target.size, last = CGRect.null
        for attempt in 0..<5 {
            // Size, move, size: the first resize can be limited by the screen the window is leaving.
            write(window, kAXSizeAttribute, .cgSize, &size)
            write(window, kAXPositionAttribute, .cgPoint, &origin)
            write(window, kAXSizeAttribute, .cgSize, &size)
            guard let now = frame(window) else { return }
            if near(now, target) { return }
            // It has settled on something else, so that's its limit.
            if attempt > 1, near(now, last) { break }
            last = now
            // Some apps take a moment to catch up.
            if !Thread.isMainThread { Thread.sleep(forTimeInterval: 0.04) }
        }
        guard !exact, let now = frame(window), let i = SnapGeometry.screenIndex(for: target, in: screens) else { return }
        var point = SnapGeometry.settle(now.size, target: target, screen: screens[i])
        write(window, kAXPositionAttribute, .cgPoint, &point)
    }
    private static func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1 && abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
    }

    private static func screens() -> [CGRect] {
        func read() -> [CGRect] {
            guard let primary = NSScreen.screens.first else { return [] }
            return NSScreen.screens.map { SnapGeometry.flip($0.visibleFrame, primaryHeight: primary.frame.height) }
        }
        return Thread.isMainThread ? read() : DispatchQueue.main.sync(execute: read)
    }

    // MARK: Other window actions

    /// The same as its red button.
    static func close() {
        withFrontWindow { _, window in
            if let button = element(window, kAXCloseButtonAttribute) { AXUIElementPerformAction(button, kAXPressAction as CFString) }
        }
    }
    /// The same as its yellow button.
    static func minimize() {
        withFrontWindow { _, window in _ = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue) }
    }

    // MARK: Finding windows

    private static func withWindow(_ o: Options, _ body: (_ app: AXUIElement, _ window: AXUIElement) -> Void) {
        if o.underPointer, withPointedWindow(body) { return }
        withFrontWindow(body)
    }

    /// False if the pointer isn't over a window.
    private static func withPointedWindow(_ body: (AXUIElement, AXUIElement) -> Void) -> Bool {
        guard let point = CGEvent(source: nil)?.location, let spot = WindowSpot.at(point, in: WindowLocator.windows()) else { return false }
        within(spot.pid) { app in
            var ref: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &ref) == .success, let all = ref as? [AXUIElement] else { return }
            let windows = all.compactMap { w in AXUIElementSetMessagingTimeout(w, 0.5); return frame(w).map { (w, $0) } }
            // A sheet or toolbar can be a window of its own, and belongs to the one around it.
            let found = windows.first { $0.1.insetBy(dx: -2, dy: -2).contains(spot.frame) && spot.frame.insetBy(dx: -2, dy: -2).contains($0.1) }
                ?? windows.first { $0.1.contains(point) }
            if let found { body(app, found.0) }
        }
        return true
    }

    private static func withFrontWindow(_ body: (AXUIElement, AXUIElement) -> Void) {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        within(pid) { app in
            guard let window = element(app, kAXFocusedWindowAttribute) else { return }
            AXUIElementSetMessagingTimeout(window, 0.5)
            body(app, window)
        }
    }

    private static func within(_ pid: pid_t, _ body: (AXUIElement) -> Void) {
        func run() {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            body(app)
        }
        // For Scurry's own window these calls run right here instead of in another app, and AppKit needs the main thread.
        if pid == getpid(), !Thread.isMainThread { DispatchQueue.main.sync { run() } } else { run() }
    }

    // MARK: Reading and writing

    private static func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, name as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        return (ref as! AXUIElement)
    }
    private static func flag(_ element: AXUIElement, _ name: String) -> Bool {
        var ref: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &ref) == .success && (ref as? Bool) == true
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
