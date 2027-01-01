import Foundation

/// Turns wheel notches into trackpad-like motion: a short ease-in, then a glide that slows by friction.
/// Notches blend into one continuous movement. Each frame is solved exactly, so it feels the same
/// at 60 Hz and 120 Hz, and it can never overshoot.
public struct SmoothScroller: Sendable {
    /// Seconds to get up to speed. Constant, which is what guarantees no overshoot when the glide changes mid-motion.
    static let easeIn = 0.032

    struct Axis: Sendable {
        var remaining = 0.0, velocity = 0.0, carry = 0.0
        /// Apps only receive whole pixels, so motion slower than one pixel a frame would stutter.
        /// Once that slow, the rest is delivered at a steady pixel a frame.
        var landing = false
        var active: Bool { remaining != 0 }

        mutating func add(_ delta: Double) {
            guard delta != 0 else { return }
            // Changing direction takes effect at once instead of fighting leftover motion.
            if remaining * delta < 0 { self = Axis() }
            remaining += delta
            landing = false
        }

        mutating func step(_ dt: Double, _ glide: Double) -> Int {
            guard active else { return 0 }
            let a = 1 / SmoothScroller.easeIn, b = 1 / glide, before = velocity
            if !landing {
                let fast = (b * remaining - velocity) / (a - b), slow = -remaining - fast
                let ea = exp(-a * dt), eb = exp(-b * dt)
                let next = -(fast * ea + slow * eb)
                velocity = -a * fast * ea - b * slow * eb
                carry += remaining - next
                remaining = next
                landing = abs(velocity) < abs(before) && abs(velocity) * dt < 1
            } else {
                let left = remaining + carry, sign = left < 0 ? -1.0 : 1.0
                let move = min(1, abs(left).rounded()) * sign
                remaining = left - move; carry = 0
                if abs(remaining) < 0.5 { self = Axis() }
                return Int(move)
            }
            // Whole pixels go out now; the fraction is kept so no distance is lost.
            var out = carry.rounded(.towardZero)
            // The frame that starts the landing must move too.
            if landing, out == 0, abs(remaining + carry) >= 1 { out = remaining + carry < 0 ? -1 : 1 }
            carry -= out
            if remaining == 0 { self = Axis() }
            return Int(out)
        }
    }

    var x = Axis(), y = Axis()
    /// How long a movement glides, in seconds.
    public var glide = 0.2 { didSet { glideX = glide } }
    /// Sideways, if that's different.
    public var glideX = 0.2
    public init() {}

    public var isActive: Bool { x.active || y.active }
    public mutating func add(dx: Double, dy: Double) { x.add(dx); y.add(dy) }
    public mutating func stop() { x = Axis(); y = Axis() }

    public mutating func step(dt: Double) -> (dx: Int, dy: Int) {
        func fit(_ g: Double) -> Double { min(max(g, 0.05), 0.6) }
        return (x.step(dt, fit(glideX)), y.step(dt, fit(glide)))
    }
}

/// Works out how far and how long each notch should travel.
public struct WheelTuner: Sendable {
    /// Distance of one unhurried notch at normal speed.
    public static let pixelsPerLine = 36.0
    private var last = -Double.infinity
    private var rate = 0.0
    public init() {}

    /// 0 = one careful notch, 1 = a fast flick.
    var urgency: Double { min(max((rate - 5) / 22, 0), 1) }

    /// Seconds of glide for a smoothness setting, before any automatic adjustment.
    public static func glide(_ smoothness: Double) -> Double { 0.06 + 0.32 * min(max(smoothness, 0), 1) }

    /// `lines` is what macOS reports for this notch on the axis that moved.
    public mutating func notch(lines: Double, at time: Double, settings: ScrollSettings) -> (pixelsPerLine: Double, glide: Double) {
        let base = Self.pixelsPerLine * settings.speed, glide = Self.glide(settings.smoothness)
        guard settings.adaptive, lines != 0 else { return (base, glide) }
        let gap = time - last
        last = time
        if gap > 0.35 { rate = 0 } else { rate += (min(abs(lines) / max(gap, 0.008), 60) - rate) * 0.35 }
        // macOS speeds the wheel up in uneven jumps; softening them keeps the motion even.
        let even = pow(max(abs(lines), 1), -0.25)
        return (base * even * (0.85 + 1.0 * urgency), glide * (0.75 + 0.6 * urgency))
    }
}
