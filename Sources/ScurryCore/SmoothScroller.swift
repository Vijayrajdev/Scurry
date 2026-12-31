import Foundation

/// Turns wheel notches into fluid motion with a critically damped spring.
/// The spring is solved exactly per frame, so it feels the same at 60 Hz and 120 Hz and cannot overshoot.
public struct SmoothScroller: Sendable {
    struct Axis: Sendable {
        var remaining = 0.0, velocity = 0.0, carry = 0.0
        var active: Bool { remaining != 0 }

        mutating func add(_ delta: Double) {
            guard delta != 0 else { return }
            // Changing direction takes effect at once instead of fighting leftover motion.
            if remaining * delta < 0 { self = Axis() }
            remaining += delta
        }

        mutating func step(_ dt: Double, _ w: Double) -> Int {
            guard active else { return 0 }
            let temp = (velocity - w * remaining) * dt
            let decay = exp(-w * dt)
            var next = (remaining - temp) * decay
            velocity = (velocity - w * temp) * decay
            if abs(next) < 0.5 && abs(velocity) < 30 { next = 0 }
            carry += remaining - next
            remaining = next
            // Whole pixels go out now; the fraction is kept so no distance is lost.
            let out = remaining == 0 ? carry.rounded() : carry.rounded(.towardZero)
            carry -= out
            if remaining == 0 { self = Axis() }
            return Int(out)
        }
    }

    var x = Axis(), y = Axis()
    /// 0 (snappy) ... 1 (floaty)
    public var smoothness = 0.4
    public init() {}

    public var isActive: Bool { x.active || y.active }
    public mutating func add(dx: Double, dy: Double) { x.add(dx); y.add(dy) }
    public mutating func stop() { x = Axis(); y = Axis() }

    public mutating func step(dt: Double) -> (dx: Int, dy: Int) {
        let w = 45 - 33 * min(max(smoothness, 0), 1)
        return (x.step(dt, w), y.step(dt, w))
    }
}
