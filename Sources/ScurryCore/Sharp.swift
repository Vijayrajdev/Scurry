import Foundation

/// How large things look on a monitor whose picture Scurry draws with four times as many points.
public struct SharpSize: Codable, Hashable, Sendable {
    public var width: Int, height: Int
    public init(width: Int, height: Int) { self.width = width; self.height = height }
    public var isSensible: Bool { (800...5120).contains(width) && (450...2880).contains(height) }

    /// Good sizes for a monitor of this many pixels: its own shape, from a little larger things to a little smaller.
    /// Empty if the monitor hasn't enough pixels to gain anything.
    public static func choices(pixelWidth w: Int, pixelHeight h: Int) -> [SharpSize] {
        guard w >= 1920, h >= 1080, w <= 7680 else { return [] }
        let sizes = [1, 0.9, 0.8, 0.75, 2.0 / 3, 0.6, 0.5].map { f -> SharpSize in
            // Even numbers, or the picture would sit between pixels.
            let width = Int((Double(w) * f / 8).rounded()) * 8
            return SharpSize(width: width, height: Int((Double(width) * Double(h) / Double(w) / 2).rounded()) * 2)
        }
        // Twice this many points have to be drawn, and graphics chips have a limit.
        return sizes.filter { $0.isSensible && $0.width * 2 <= 7680 && $0.width >= 1280 }
    }
}

public enum ExtraLight {
    /// How far past the usual white Scurry goes at most. The panel itself can do more for a moment, but not all day.
    public static let most = 1.6
    /// What to ask for now. nil is none. Heat and a low battery come first.
    public static func allowed(wanted: Double?, headroom: Double, heat: Int, battery: Double?, isPluggedIn: Bool) -> Double? {
        guard let wanted, wanted > 1.01, headroom >= 3, heat < 2 else { return nil }
        if !isPluggedIn, let battery, battery < 0.2 { return nil }
        return min(wanted, most, headroom)
    }
}

public enum DisplaysOff {
    /// Which displays may be turned off so that one always stays on.
    public static func canTurnOff(_ d: UInt32, on: Set<UInt32>) -> Bool { on.contains(d) && on.count > 1 }
}
