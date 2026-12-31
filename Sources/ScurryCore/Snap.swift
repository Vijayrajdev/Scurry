import CoreGraphics

public enum SnapPosition: String, Codable, CaseIterable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centerThird, rightThird
    case maximize, center, nextDisplay
}

/// Window geometry in Accessibility coordinates: origin at the top left of the primary screen, y down.
public enum SnapGeometry {
    /// Converts an AppKit rect (origin bottom left of the primary screen, y up).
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

    public static func frame(_ p: SnapPosition, window: CGRect, screens: [CGRect]) -> CGRect? {
        guard let i = screenIndex(for: window, in: screens) else { return nil }
        let s = screens[i]
        func part(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: s.minX + s.width * x, y: s.minY + s.height * y, width: s.width * w, height: s.height * h)
        }
        switch p {
        case .leftHalf: return part(0, 0, 0.5, 1)
        case .rightHalf: return part(0.5, 0, 0.5, 1)
        case .topHalf: return part(0, 0, 1, 0.5)
        case .bottomHalf: return part(0, 0.5, 1, 0.5)
        case .topLeft: return part(0, 0, 0.5, 0.5)
        case .topRight: return part(0.5, 0, 0.5, 0.5)
        case .bottomLeft: return part(0, 0.5, 0.5, 0.5)
        case .bottomRight: return part(0.5, 0.5, 0.5, 0.5)
        case .leftThird: return part(0, 0, 1 / 3, 1)
        case .centerThird: return part(1 / 3, 0, 1 / 3, 1)
        case .rightThird: return part(2 / 3, 0, 1 / 3, 1)
        case .maximize: return s
        case .center:
            let w = min(window.width, s.width), h = min(window.height, s.height)
            return CGRect(x: s.midX - w / 2, y: s.midY - h / 2, width: w, height: h)
        case .nextDisplay:
            let t = screens[(i + 1) % screens.count]
            let w = min(window.width, t.width), h = min(window.height, t.height)
            return CGRect(x: t.midX - w / 2, y: t.midY - h / 2, width: w, height: h)
        }
    }
}
