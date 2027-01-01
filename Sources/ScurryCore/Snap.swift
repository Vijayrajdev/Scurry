import CoreGraphics

public enum SnapPosition: String, Codable, CaseIterable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centerThird, rightThird
    case leftTwoThirds, rightTwoThirds
    case topLeftSixth, topCenterSixth, topRightSixth, bottomLeftSixth, bottomCenterSixth, bottomRightSixth
    case maximize, center, previousDisplay, nextDisplay, restore

    /// The part of the screen it fills, from 0 to 1.
    var part: CGRect? {
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
        let t: CGFloat = 1 / 3
        return switch self {
        case .leftHalf: r(0, 0, 0.5, 1)
        case .rightHalf: r(0.5, 0, 0.5, 1)
        case .topHalf: r(0, 0, 1, 0.5)
        case .bottomHalf: r(0, 0.5, 1, 0.5)
        case .topLeft: r(0, 0, 0.5, 0.5)
        case .topRight: r(0.5, 0, 0.5, 0.5)
        case .bottomLeft: r(0, 0.5, 0.5, 0.5)
        case .bottomRight: r(0.5, 0.5, 0.5, 0.5)
        case .leftThird: r(0, 0, t, 1)
        case .centerThird: r(t, 0, t, 1)
        case .rightThird: r(2 * t, 0, t, 1)
        case .leftTwoThirds: r(0, 0, 2 * t, 1)
        case .rightTwoThirds: r(t, 0, 2 * t, 1)
        case .topLeftSixth: r(0, 0, t, 0.5)
        case .topCenterSixth: r(t, 0, t, 0.5)
        case .topRightSixth: r(2 * t, 0, t, 0.5)
        case .bottomLeftSixth: r(0, 0.5, t, 0.5)
        case .bottomCenterSixth: r(t, 0.5, t, 0.5)
        case .bottomRightSixth: r(2 * t, 0.5, t, 0.5)
        case .maximize: r(0, 0, 1, 1)
        case .center, .previousDisplay, .nextDisplay, .restore: nil
        }
    }

    /// Doing a half again makes it two thirds, then one third, then a half.
    func part(step: Int) -> CGRect? {
        let size: CGFloat = [0.5, 2.0 / 3, 1.0 / 3][((step % 3) + 3) % 3]
        return switch self {
        case .leftHalf: CGRect(x: 0, y: 0, width: size, height: 1)
        case .rightHalf: CGRect(x: 1 - size, y: 0, width: size, height: 1)
        case .topHalf: CGRect(x: 0, y: 0, width: 1, height: size)
        case .bottomHalf: CGRect(x: 0, y: 1 - size, width: 1, height: size)
        default: part
        }
    }
    var cycles: Bool { [.leftHalf, .rightHalf, .topHalf, .bottomHalf].contains(self) }
}

/// Window geometry in Accessibility coordinates: origin at the top left of the primary screen, y down.
public enum SnapGeometry {
    /// Converts an AppKit rect (origin bottom left of the primary screen, y up), or back again.
    public static func flip(_ r: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    public static func screenIndex(for window: CGRect, in screens: [CGRect]) -> Int? {
        guard !screens.isEmpty else { return nil }
        func overlap(_ s: CGRect) -> CGFloat {
            let i = s.intersection(window); return i.isNull ? 0 : i.width * i.height
        }
        return screens.indices.max { overlap(screens[$0]) < overlap(screens[$1]) }
    }

    /// `gap` is left around the screen's edges and between windows side by side.
    public static func frame(_ p: SnapPosition, step: Int = 0, window: CGRect, screens: [CGRect], gap: CGFloat = 0) -> CGRect? {
        guard let i = screenIndex(for: window, in: screens) else { return nil }
        let s = screens[i]
        if let part = p.part(step: step) {
            func inset(_ edge: CGFloat) -> CGFloat { edge < 0.001 || edge > 0.999 ? gap : gap / 2 }
            let l = inset(part.minX), t = inset(part.minY), r = inset(part.maxX), b = inset(part.maxY)
            return CGRect(x: s.minX + s.width * part.minX + l, y: s.minY + s.height * part.minY + t,
                          width: s.width * part.width - l - r, height: s.height * part.height - t - b)
        }
        switch p {
        case .center:
            let w = min(window.width, s.width), h = min(window.height, s.height)
            return CGRect(x: s.midX - w / 2, y: s.midY - h / 2, width: w, height: h)
        case .nextDisplay, .previousDisplay:
            guard screens.count > 1 else { return nil }
            let t = screens[(i + (p == .nextDisplay ? 1 : screens.count - 1)) % screens.count]
            // The same share of the new screen as of the old one, and all of it in view.
            let w = min(window.width / s.width, 1) * t.width, h = min(window.height / s.height, 1) * t.height
            let x = t.minX + (window.minX - s.minX) / s.width * t.width, y = t.minY + (window.minY - s.minY) / s.height * t.height
            return CGRect(x: min(max(x, t.minX), t.maxX - w), y: min(max(y, t.minY), t.maxY - h), width: w, height: h)
        default: return nil
        }
    }

    /// Where to put a window that wouldn't take the size it was given, so it stays against the same edge and on the screen.
    public static func settle(_ actual: CGSize, target: CGRect, screen: CGRect) -> CGPoint {
        func place(_ low: CGFloat, _ high: CGFloat, _ size: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGFloat {
            let atEnd = abs(to - high) < abs(low - from)
            let start = atEnd ? high - size : low
            return max(min(start, to - size), from)
        }
        return CGPoint(x: place(target.minX, target.maxX, actual.width, screen.minX, screen.maxX),
                       y: place(target.minY, target.maxY, actual.height, screen.minY, screen.maxY))
    }
}

/// Remembers where windows were before they were snapped.
public struct SnapMemory<Window: Hashable> {
    struct Entry { var original: CGRect, snapped: CGRect, target: CGRect, position: SnapPosition, step: Int, used: Int }
    private var entries: [Window: Entry] = [:]
    private var clock = 0
    static var limit: Int { 60 }
    public init() {}

    private func current(_ w: Window, _ frame: CGRect) -> Entry? {
        // Somebody moving the window by hand starts a new story.
        // A slow app may reach its target only after it was last looked at.
        guard let e = entries[w], Self.near(e.snapped, frame) || Self.near(e.target, frame) else { return nil }
        return e
    }
    private static func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 3 && abs(a.minY - b.minY) < 3 && abs(a.width - b.width) < 3 && abs(a.height - b.height) < 3
    }
    public func step(_ p: SnapPosition, window: Window, frame: CGRect, cycles: Bool) -> Int {
        guard cycles, p.cycles, let e = current(window, frame), e.position == p else { return 0 }
        return (e.step + 1) % 3
    }
    public mutating func snapped(_ window: Window, from: CGRect, to: CGRect, target: CGRect? = nil, _ p: SnapPosition, step: Int) {
        clock += 1
        entries[window] = Entry(original: current(window, from)?.original ?? from, snapped: to, target: target ?? to, position: p, step: step, used: clock)
        if entries.count > Self.limit, let oldest = entries.min(by: { $0.value.used < $1.value.used }) { entries[oldest.key] = nil }
    }
    /// Where the window was before it was first snapped, if it's still where Scurry put it.
    public func original(_ window: Window, frame: CGRect) -> CGRect? { current(window, frame)?.original }
    public mutating func forget(_ window: Window) { entries[window] = nil }
}
