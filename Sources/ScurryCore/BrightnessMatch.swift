import Foundation

/// Turns the MacBook's brightness into a monitor's. The same percentage isn't equally bright on two screens.
public struct BrightnessMatch: Codable, Equatable, Sendable {
    public struct Pair: Codable, Equatable, Sendable {
        public var mac: Double, monitor: Double
        public init(mac: Double, monitor: Double) { self.mac = mac; self.monitor = monitor }
    }
    /// How far apart two pairs have to be.
    public static let apart = 0.1
    public private(set) var pairs: [Pair]
    /// A fair guess until someone matches the screens by eye.
    public static let guess = BrightnessMatch([Pair(mac: 0.1, monitor: 0.05), Pair(mac: 0.5, monitor: 0.45), Pair(mac: 0.9, monitor: 0.9)])

    public init(_ pairs: [Pair]) {
        self.pairs = []
        for p in pairs { set(p) }
        if self.pairs.isEmpty { self.pairs = [Pair(mac: 0.5, monitor: 0.5)] }
    }
    public init(from decoder: Decoder) throws {
        enum K: CodingKey { case pairs }
        self.init(try decoder.container(keyedBy: K.self).decode([Pair].self, forKey: .pairs))
    }

    public func level(_ mac: Double) -> Double {
        let first = pairs.first!, last = pairs.last!
        if !mac.isFinite || mac <= first.mac { return first.monitor }
        if mac >= last.mac { return last.monitor }
        let i = pairs.firstIndex { $0.mac >= mac }!, a = pairs[i - 1], b = pairs[i]
        return a.monitor + (b.monitor - a.monitor) * (mac - a.mac) / max(b.mac - a.mac, 0.0001)
    }

    /// Adds a pair somebody chose. It takes the place of any too close to it, and the rest move so that
    /// a brighter MacBook never means a darker monitor.
    public mutating func set(_ p: Pair) {
        guard p.mac.isFinite, p.monitor.isFinite else { return }
        let new = Pair(mac: min(max(p.mac, 0), 1), monitor: min(max(p.monitor, 0), 1))
        pairs.removeAll { abs($0.mac - new.mac) < Self.apart - 1e-9 }
        for i in pairs.indices { pairs[i].monitor = pairs[i].mac < new.mac ? min(pairs[i].monitor, new.monitor) : max(pairs[i].monitor, new.monitor) }
        pairs.append(new)
        pairs.sort { $0.mac < $1.mac }
    }
}

/// Levels on the way from one to another, so the picture doesn't jump.
public enum LevelGlide {
    public static func steps(from a: Double, to b: Double) -> [Double] {
        guard abs(b - a) >= 0.03 else { return [b] }
        return (1...4).map { a + (b - a) * Double($0) / 5 } + [b]
    }
}

/// How white looks beside another screen, and what to lower to fix it. Raising a colour can lose detail in white.
public enum WhiteTint: CaseIterable, Sendable {
    case blue, yellow, green, pink
    public struct Colours: Equatable, Codable, Sendable {
        public var red: Int, green: Int, blue: Int
        public init(red: Int, green: Int, blue: Int) { self.red = red; self.green = green; self.blue = blue }
    }
    /// `most` is as far as the controls go. Nothing drops below a quarter of that.
    public func corrected(_ c: Colours, most: Int) -> Colours {
        let step = max(1, most / 50)
        func lower(_ v: Int) -> Int { max(v - step, min(v, most / 4)) }
        var c = c
        switch self {
        case .blue: c.blue = lower(c.blue)
        case .yellow: c.red = lower(c.red); c.green = lower(c.green)
        case .green: c.green = lower(c.green)
        case .pink: c.red = lower(c.red); c.blue = lower(c.blue)
        }
        return c
    }
}
