import Foundation

/// A window on screen, as the mouse needs to know it.
public struct WindowSpot: Equatable, Sendable {
    public var frame: CGRect, layer: Int, app: String?, pid: Int32
    public init(frame: CGRect, layer: Int, app: String?, pid: Int32 = 0) { self.frame = frame; self.layer = layer; self.app = app; self.pid = pid }
    /// Ordinary and floating windows. The Dock and some utilities cover the whole screen with see-through
    /// windows in higher layers, and the desktop is in lower ones, so those don't count.
    public static let layers = 0...8

    /// The window at a point. `spots` runs from front to back.
    public static func at(_ point: CGPoint, in spots: [WindowSpot]) -> WindowSpot? {
        spots.first { layers.contains($0.layer) && $0.frame.contains(point) }
    }
    public static func app(at point: CGPoint, in spots: [WindowSpot]) -> String? { at(point, in: spots)?.app }
}

/// Everything the input thread needs, worked out beforehand so the mouse never waits.
public struct InputSettings: Equatable, Sendable {
    /// For the app in front, which is where shortcuts go.
    public var front = ResolvedProfile()
    public var frontApp: String?
    var everyApp = ResolvedProfile()
    var apps: [String: ResolvedProfile] = [:]
    public var wheelKeys = WheelKeys()
    public var holdsPointer = true
    /// macOS's own natural scrolling turns the wheel's numbers around.
    public var flipped = true
    public init() {}

    /// Without settings of their own, apps don't need telling apart.
    public var scrollingNeedsApp: Bool { !apps.isEmpty || wheelKeys[.zoom] != nil }
    public var buttonsNeedApp: Bool { apps.values.contains { $0.isOff || !$0.leavesAlone.isEmpty } }

    /// The wheel scrolls the window under the pointer, so its app decides. nil means there's no window there.
    public func scrolling(over app: String?) -> ResolvedProfile { app.map { apps[$0] ?? everyApp } ?? front }

    /// What a button does, or nil to send the press through untouched. An app under the pointer can ask for the button itself.
    /// Otherwise the app in front decides, because that's the one shortcuts reach.
    public func actions(for button: Int, held: ModifierSet, over app: String?) -> [Trigger: Action]? {
        let under = scrolling(over: app)
        if under.isOff || under.leavesAlone.contains(button) { return nil }
        return front.actions(for: button, held: held)
    }
    public func tilts(held: ModifierSet, over app: String?) -> [Trigger: Action] {
        let under = scrolling(over: app)
        return under.isOff || under.leavesAlone.contains(2) ? [:] : front.tiltActions(held: held)
    }
}

extension AppConfig {
    public func inputSettings(front: String?, flipped: Bool) -> InputSettings {
        var s = InputSettings()
        s.front = resolved(for: front); s.frontApp = front; s.everyApp = resolved(for: nil)
        for p in appProfiles { if let id = p.bundleID { s.apps[id] = resolved(for: id) } }
        s.wheelKeys = wheelKeys ?? WheelKeys()
        s.holdsPointer = holdsPointer
        s.flipped = flipped
        return s
    }
}

/// Keeps the pointer where it was while a gesture is dragged. Whatever goes wrong, it lets go again:
/// after a pause, after a limit, and whenever the caller says so.
public final class PointerHold {
    /// Without movement for this long, the button may never come up, for example if the mouse was unplugged.
    public static let idleLimit = 3.0
    /// The most one press can hold the pointer.
    public static let limit = 10.0
    private let lock: (CGPoint) -> Void, unlock: (CGPoint) -> Void
    private var anchor = CGPoint.zero, started = 0.0, moved = 0.0
    /// This press has used up its time.
    private var isSpent = false
    public private(set) var isHeld = false
    public init(lock: @escaping (CGPoint) -> Void, unlock: @escaping (CGPoint) -> Void) { self.lock = lock; self.unlock = unlock }
    deinit { release() }

    public func pressed(at point: CGPoint) { release(); anchor = point; isSpent = false; started = 0 }
    public func dragged(to point: CGPoint, at time: Double) {
        guard !isSpent else { return }
        if started == 0 { started = time }
        moved = time
        if time - started > Self.limit { isSpent = true; release(); return }
        // Again if it slipped away, in case macOS didn't keep it still.
        if !isHeld || abs(point.x - anchor.x) > 1 || abs(point.y - anchor.y) > 1 { isHeld = true; lock(anchor) }
    }
    /// Call now and then while held.
    public func check(at time: Double) {
        if isHeld, time - moved > Self.idleLimit || time - started > Self.limit { release() }
    }
    public func release() {
        guard isHeld else { return }
        isHeld = false
        unlock(anchor)
    }
}
