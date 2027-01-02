import Foundation

/// A window on screen, as the mouse needs to know it.
public struct WindowSpot: Equatable, Sendable {
    public var frame: CGRect, layer: Int, app: String?, pid: Int32, id: Int
    public init(frame: CGRect, layer: Int, app: String?, pid: Int32 = 0, id: Int = 0) { self.id = id; self.frame = frame; self.layer = layer; self.app = app; self.pid = pid }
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
    /// One mouse's settings in every app.
    struct Table: Equatable, Sendable {
        var front = ResolvedProfile(), everyApp = ResolvedProfile(), apps: [String: ResolvedProfile] = [:]
        func scrolling(over app: String?) -> ResolvedProfile { app.map { apps[$0] ?? everyApp } ?? front }
    }
    var usual = Table()
    var mice: [MouseID: Table] = [:]
    public var frontApp: String?
    public var wheelKeys = WheelKeys()
    public var holdsPointer = true
    public var spacesFollow = false
    /// macOS's own natural scrolling turns the wheel's numbers around.
    public var flipped = true
    public init() {}

    private func table(_ mouse: MouseID?) -> Table { mouse.flatMap { mice[$0] } ?? usual }
    private var tables: [Table] { [usual] + mice.values }

    /// Without settings of their own, mice don't need telling apart.
    public var needsMouse: Bool { !mice.isEmpty }
    /// The same for apps.
    public var scrollingNeedsApp: Bool { !usual.apps.isEmpty || wheelKeys[.zoom] != nil }
    public var buttonsNeedApp: Bool { tables.contains { $0.apps.values.contains { $0.isOff || !$0.leavesAlone.isEmpty } } }

    /// For the app in front, which is where shortcuts go.
    public func front(_ mouse: MouseID? = nil) -> ResolvedProfile { table(mouse).front }

    /// The wheel scrolls the window under the pointer, so its app decides. nil means there's no window there.
    public func scrolling(over app: String?, mouse: MouseID? = nil) -> ResolvedProfile { table(mouse).scrolling(over: app) }

    /// What a button does, or nil to send the press through untouched. An app under the pointer can ask for the button itself.
    /// Otherwise the app in front decides, because that's the one shortcuts reach.
    public func actions(for button: Int, held: ModifierSet, over app: String?, mouse: MouseID? = nil) -> [Trigger: Action]? {
        let t = table(mouse), under = t.scrolling(over: app)
        if under.isOff || under.leavesAlone.contains(button) { return nil }
        return t.front.actions(for: button, held: held)
    }
    public func tilts(held: ModifierSet, over app: String?, mouse: MouseID? = nil) -> [Trigger: Action] {
        let t = table(mouse), under = t.scrolling(over: app)
        return under.isOff || under.leavesAlone.contains(2) ? [:] : t.front.tiltActions(held: held)
    }
}

extension AppConfig {
    /// `scrollsByItself` are the running apps that smooth scrolling themselves.
    public func inputSettings(front: String?, flipped: Bool, scrollsByItself: Set<String> = []) -> InputSettings {
        var s = InputSettings()
        let ids = Set((appProfiles + mouseProfiles).compactMap(\.bundleID)).union(scrollsByItself)
        func table(_ mouse: MouseID?) -> InputSettings.Table {
            func settings(_ id: String?) -> ResolvedProfile { resolved(for: id, mouse: mouse, scrollsByItself: id.map(scrollsByItself.contains) ?? false) }
            return InputSettings.Table(front: settings(front), everyApp: settings(nil), apps: Dictionary(uniqueKeysWithValues: ids.map { ($0, settings($0)) }))
        }
        s.usual = table(nil); s.frontApp = front
        for m in mice { s.mice[m.mouse] = table(m.mouse) }
        s.wheelKeys = wheelKeys ?? WheelKeys()
        s.holdsPointer = holdsPointer; s.spacesFollow = spacesFollow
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
