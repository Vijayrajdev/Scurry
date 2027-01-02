import Foundation

/// One finger on a trackpad at one moment. Positions are in millimetres from the bottom left corner.
public struct PadTouch: Equatable, Sendable {
    public var id: Int, x: Double, y: Double
    /// The longer side of the patch that touches, in millimetres. A palm's is much longer than a fingertip's.
    public var length: Double
    public init(id: Int, x: Double, y: Double, length: Double = 8) { self.id = id; self.x = x; self.y = y; self.length = length }
    static let palm = 19.0
    var isPalm: Bool { length >= Self.palm }
}

/// Finds slides, corners, taps and swipes in what a trackpad reports. It keeps only where each finger came down.
public struct PadRecognizer: Sendable {
    public enum Output: Equatable, Sendable {
        case slideBegan(PadEdge)
        /// Millimetres since last time. Up and right are more.
        case slid(PadEdge, Double)
        case slideEnded(PadEdge)
        case doubleTapped(PadCorner), held(PadCorner)
        case threeFingerTap
        /// Two fingers together. Useful only over a title bar, which whoever asked has to check.
        case swiped(Trigger)
    }
    /// What else matters when a finger comes down.
    public struct Now: Sendable {
        public var time: Double, keys: ModifierSet, sinceTyping: Double
        public init(time: Double, keys: ModifierSet = [], sinceTyping: Double = .infinity) { self.time = time; self.keys = keys; self.sinceTyping = sinceTyping }
    }
    static let typingPause = 0.5, tapTime = 0.25, betweenTaps = 0.4, holdTime = 0.5, still = 2.5, slideStart = 3.0, swipe = 14.0

    public var settings: TrackpadSettings
    public var width: Double, height: Double
    private enum Phase: Equatable { case waiting, corner(PadCorner), edge(PadEdge), sliding(PadEdge), done }
    private struct Finger { var x: Double, y: Double, startX: Double, startY: Double }
    private var phase = Phase.waiting, fingers: [Int: Finger] = [:], began = 0.0, most = 0, farthest = 0.0, hasPalm = false, hasSwiped = false
    private var lastTap: (corner: PadCorner, time: Double)?

    public init(settings: TrackpadSettings, width: Double, height: Double) { self.settings = settings; self.width = width; self.height = height }

    public var isSliding: Bool { if case .sliding = phase { true } else { false } }

    /// Stops whatever is going on, for example because the trackpad went away.
    public mutating func cancel() -> [Output] {
        defer { fingers = [:]; phase = .waiting; lastTap = nil }
        if case .sliding(let e) = phase { return [.slideEnded(e)] }
        return []
    }

    public mutating func frame(_ all: [PadTouch], _ now: Now) -> [Output] {
        var out: [Output] = []
        let touches = all.filter { !$0.isPalm }, wasEmpty = fingers.isEmpty
        if touches.count != all.count { hasPalm = true }
        if touches.isEmpty {
            if !wasEmpty { out += lifted(now.time) }
            fingers = [:]; if all.isEmpty { hasPalm = false; phase = .waiting }
            return out
        }
        if wasEmpty { began = now.time; most = 0; farthest = 0; hasSwiped = false; phase = .waiting }
        let before = fingers
        fingers = Dictionary(touches.map { t in
            let old = before[t.id]
            return (t.id, Finger(x: t.x, y: t.y, startX: old?.startX ?? t.x, startY: old?.startY ?? t.y))
        }, uniquingKeysWith: { $1 })
        most = max(most, fingers.count)
        farthest = max(farthest, fingers.values.map { hypot($0.x - $0.startX, $0.y - $0.startY) }.max() ?? 0)

        if fingers.count > 1 || hasPalm {
            // A second finger means scrolling or something else.
            if case .sliding(let e) = phase { out.append(.slideEnded(e)) }
            phase = .done; lastTap = nil
            if fingers.count == 2, most == 2, !hasPalm, !hasSwiped, let way = swipe() { hasSwiped = true; out.append(.swiped(way)) }
            return out
        }
        guard let (id, f) = fingers.first else { return out }
        if wasEmpty { phase = start(f, now) }
        switch phase {
        case .waiting, .done: break
        case .corner(let c):
            if farthest > Self.still { phase = .done; lastTap = nil }
            else if now.time - began >= Self.holdTime { phase = .done; lastTap = nil; if settings[c].hold != nil { out.append(.held(c)) } }
        case .edge(let e):
            let (along, across) = e.split(f.x - f.startX, f.y - f.startY)
            if abs(across) > 2, abs(across) > abs(along) * 0.7 { phase = .done }
            else if abs(along) >= Self.slideStart { phase = .sliding(e); out.append(.slideBegan(e)) }
        case .sliding(let e):
            guard let old = before[id] else { break }
            let along = e.split(f.x - old.x, f.y - old.y).along
            if along != 0 { out.append(.slid(e, along)) }
        }
        return out
    }

    /// What a finger that has just come down alone may do.
    private func start(_ f: Finger, _ now: Now) -> Phase {
        if settings.waitsAfterTyping, now.sinceTyping < Self.typingPause { return .done }
        if let k = settings.requiredKey, !now.keys.isSuperset(of: k.set) { return .done }
        if let c = corner(f.x, f.y), settings[c].doubleTap != nil || settings[c].hold != nil { return .corner(c) }
        guard settings.slides, let e = edge(f.x, f.y), settings[e] != .off else { return .done }
        if settings.lowerPartOnly, e == .left || e == .right, f.y > height * 0.6 { return .done }
        return .edge(e)
    }
    private func corner(_ x: Double, _ y: Double) -> PadCorner? {
        let s = settings.cornerSize, isLeft = x <= s, isRight = x >= width - s, isLow = y <= s, isHigh = y >= height - s
        return isLeft && isHigh ? .topLeft : isRight && isHigh ? .topRight : isLeft && isLow ? .bottomLeft : isRight && isLow ? .bottomRight : nil
    }
    private func edge(_ x: Double, _ y: Double) -> PadEdge? {
        let near: [(PadEdge, Double)] = [(.left, x), (.right, width - x), (.top, height - y), (.bottom, y)]
        // In a corner, the nearer edge that does something.
        return near.filter { $0.1 <= settings.edgeWidth && settings[$0.0] != .off }.min { $0.1 < $1.1 }?.0
    }
    private func swipe() -> Trigger? {
        let moves = fingers.values.map { ($0.x - $0.startX, $0.y - $0.startY) }
        func all(_ test: ((Double, Double)) -> Bool) -> Bool { moves.allSatisfy(test) }
        if all({ $0.0 <= -Self.swipe && abs($0.1) < -$0.0 * 0.6 }) { return .dragLeft }
        if all({ $0.0 >= Self.swipe && abs($0.1) < $0.0 * 0.6 }) { return .dragRight }
        if all({ $0.1 >= Self.swipe && abs($0.0) < $0.1 * 0.6 }) { return .dragUp }
        if all({ $0.1 <= -Self.swipe && abs($0.0) < -$0.1 * 0.6 }) { return .dragDown }
        return nil
    }

    private mutating func lifted(_ time: Double) -> [Output] {
        let isTap = time - began <= Self.tapTime && farthest <= Self.still && !hasPalm
        switch phase {
        case .sliding(let e): return [.slideEnded(e)]
        case .corner(let c):
            guard isTap else { lastTap = nil; return [] }
            if let l = lastTap, l.corner == c, time - l.time <= Self.betweenTaps + Self.tapTime { lastTap = nil; return settings[c].doubleTap != nil ? [.doubleTapped(c)] : [] }
            lastTap = (c, time); return []
        default: return most == 3 && isTap && settings.threeFingerTap != nil ? [.threeFingerTap] : []
        }
    }
}

private extension PadEdge {
    /// A movement as along this edge and away from it.
    func split(_ dx: Double, _ dy: Double) -> (along: Double, across: Double) { self == .left || self == .right ? (dy, dx) : (dx, dy) }
}

/// Turns millimetres into whole steps, and keeps what's left over for the next one.
public struct SlideSteps: Sendable {
    private var rest = 0.0
    public init() {}
    public mutating func move(_ mm: Double, step: Double) -> Int {
        guard mm.isFinite, step > 0 else { return 0 }
        // Turning back starts afresh, so the first step the other way isn't late.
        if mm * rest < 0 { rest = 0 }
        rest += mm
        let n = (rest / step).rounded(.towardZero)
        rest -= n * step
        return Int(max(min(n, 50), -50))
    }
    /// Millimetres for one step of a level: 70% of the edge is the whole range.
    public static func levelStep(percent: Int, edge: Double, sensitivity: Double, isFine: Bool) -> Double {
        let whole = max(edge, 20) * 0.7 / max(sensitivity, 0.1)
        return whole * Double(isFine ? 1 : max(percent, 1)) / 100 * (isFine ? 3 : 1)
    }
}
