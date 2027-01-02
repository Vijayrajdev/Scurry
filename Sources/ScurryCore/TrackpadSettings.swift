import Foundation

public enum PadEdge: String, Codable, CaseIterable, Sendable { case left, right, top, bottom }
public enum PadCorner: String, Codable, CaseIterable, Sendable { case topLeft, topRight, bottomLeft, bottomRight }

/// What sliding a finger along an edge changes.
public enum EdgeUse: String, Codable, CaseIterable, Sendable {
    case off, brightness, volume, keyboardLight, zoom, scrub, tracks, apps
    /// Millimetres of sliding for one step, for uses that go in steps and not in percent. nil for levels.
    public var stepLength: Double? { switch self { case .off, .brightness, .volume, .keyboardLight: nil; case .zoom, .scrub: 7; case .apps: 12; case .tracks: 30 } }
    /// A finger moves up or down the sides, and left or right along the top and bottom.
    public static func choices(for e: PadEdge) -> [EdgeUse] {
        e == .left || e == .right ? [.off, .brightness, .volume, .keyboardLight, .zoom] : [.off, .keyboardLight, .zoom, .scrub, .tracks, .apps, .brightness, .volume]
    }
}

/// Everything starts off. Scurry reads the trackpad only while something here is on.
public struct TrackpadSettings: Codable, Equatable, Sendable {
    public var slides = false
    public var left = EdgeUse.brightness, right = EdgeUse.volume, top = EdgeUse.off, bottom = EdgeUse.off
    /// Millimetres from the edge.
    public var edgeWidth = 9.0
    /// 1 is most of the edge for the whole range.
    public var sensitivity = 1.0
    public struct Corner: Codable, Hashable, Sendable { public var corner: PadCorner, doubleTap: Action?, hold: Action?; public init(_ c: PadCorner) { corner = c } }
    public var corners: [Corner] = []
    public var cornerSize = 14.0
    /// Slides and corners wait until a moment after typing.
    public var waitsAfterTyping = true
    public var requiredKey: ModifierKey?
    /// Only slides that start in the lower part of the sides count.
    public var lowerPartOnly = false
    /// Apps that get the whole trackpad to themselves.
    public var offApps: [String] = []
    public var holdsPointer = true
    public var ticks = true
    public var threeFingerTap: Action?
    public var titleSwipes = false
    public init() {}

    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), usual = TrackpadSettings()
        func get<T: Decodable>(_ k: CodingKeys, _ or: T) throws -> T { try c.decodeIfPresent(T.self, forKey: k) ?? or }
        slides = try get(.slides, usual.slides); left = try get(.left, usual.left); right = try get(.right, usual.right); top = try get(.top, usual.top); bottom = try get(.bottom, usual.bottom)
        edgeWidth = try get(.edgeWidth, usual.edgeWidth); sensitivity = try get(.sensitivity, usual.sensitivity)
        corners = try get(.corners, []); cornerSize = try get(.cornerSize, usual.cornerSize)
        waitsAfterTyping = try get(.waitsAfterTyping, true); requiredKey = try c.decodeIfPresent(ModifierKey.self, forKey: .requiredKey); lowerPartOnly = try get(.lowerPartOnly, false)
        offApps = try get(.offApps, []); holdsPointer = try get(.holdsPointer, true); ticks = try get(.ticks, true)
        threeFingerTap = try c.decodeIfPresent(Action.self, forKey: .threeFingerTap); titleSwipes = try get(.titleSwipes, false)
    }

    public subscript(edge: PadEdge) -> EdgeUse {
        get { switch edge { case .left: left; case .right: right; case .top: top; case .bottom: bottom } }
        set { switch edge { case .left: left = newValue; case .right: right = newValue; case .top: top = newValue; case .bottom: bottom = newValue } }
    }
    public subscript(corner: PadCorner) -> Corner {
        get { corners.first { $0.corner == corner } ?? Corner(corner) }
        set { corners.removeAll { $0.corner == corner }; if newValue != Corner(corner) { corners.append(newValue) } }
    }
    public var usesCorners: Bool { corners.contains { $0.doubleTap != nil || $0.hold != nil } }
    /// How many gestures are in use.
    public var count: Int {
        (slides ? PadEdge.allCases.filter { self[$0] != .off }.count : 0) + actions.count + (titleSwipes ? 1 : 0)
    }
    /// Whether the trackpad has to be read at all.
    public var isNeeded: Bool { slides && PadEdge.allCases.contains { self[$0] != .off } || usesCorners || threeFingerTap != nil || titleSwipes }

    public static let widthRange = 4.0...20.0, sensitivityRange = 0.4...2.5, cornerRange = 8.0...25.0
    var actions: [Action] { corners.flatMap { [$0.doubleTap, $0.hold].compactMap { $0 } } + [threeFingerTap].compactMap { $0 } }
    mutating func changeActions(_ change: (Action) -> Action) {
        for i in corners.indices { corners[i].doubleTap = corners[i].doubleTap.map(change); corners[i].hold = corners[i].hold.map(change) }
        threeFingerTap = threeFingerTap.map(change)
    }
    func sanitized() -> TrackpadSettings {
        func fit(_ v: Double, _ r: ClosedRange<Double>, _ usual: Double) -> Double { v.isFinite ? min(max(v, r.lowerBound), r.upperBound) : usual }
        var t = self, seen = Set<PadCorner>()
        t.edgeWidth = fit(edgeWidth, Self.widthRange, 9); t.sensitivity = fit(sensitivity, Self.sensitivityRange, 1); t.cornerSize = fit(cornerSize, Self.cornerRange, 14)
        t.corners = corners.filter { seen.insert($0.corner).inserted }
        t.offApps = Array(offApps.prefix(100))
        return t
    }
}
