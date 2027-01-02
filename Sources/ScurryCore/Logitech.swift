import Foundation

/// Extras for Logitech mice. Off until someone turns them on.
public struct LogitechSettings: Codable, Equatable, Sendable {
    public var isOn = false
    public var gestureButton = true
    /// Dots per inch. nil leaves the mouse as it is.
    public var dpi: Int?
    /// What the wheel by the thumb does. nil leaves it scrolling sideways.
    public var thumb: String?
    public var thumbSet: WheelSet? { get { thumb.flatMap(WheelSet.init) } set { thumb = newValue == .off ? nil : newValue?.rawValue } }
    public init() {}
    func sanitized() -> LogitechSettings {
        var l = self
        if let d = dpi, !(50...32_000).contains(d) { l.dpi = nil }
        l.thumbSet = thumbSet
        return l
    }
    /// The number Scurry gives the gesture button, which macOS never hears about.
    public static let button = 20
}

/// Logitech's own messages to its mice, from their published description. This only builds and reads the bytes.
public enum HIDPP {
    public enum Feature: UInt16, CaseIterable, Sendable { case controls = 0x1B04, dpi = 0x2201, thumbWheel = 0x2150 }
    /// The button under the thumb on MX mice, and the same on some others.
    public static let gestureControls: [UInt16] = [0x00C3, 0x00D0]
    public static let vendor = 0x046D
    public static let length = 20, mine: UInt8 = 0x0A

    public static func message(device: UInt8, feature: UInt8, function: UInt8, _ values: [UInt8] = []) -> [UInt8] {
        var m = [0x11, device, feature, function << 4 | mine] + values.prefix(16)
        m += [UInt8](repeating: 0, count: length - m.count)
        return m
    }
    /// Asks where a feature is. Zero in the answer means the mouse doesn't have it.
    public static func find(_ f: Feature, device: UInt8) -> [UInt8] { message(device: device, feature: 0, function: 0, [UInt8(f.rawValue >> 8), UInt8(f.rawValue & 0xFF)]) }
    public static func ping(device: UInt8) -> [UInt8] { message(device: device, feature: 0, function: 1, [0, 0, 0x5C]) }
    public static func control(at i: UInt8, feature: UInt8, device: UInt8) -> [UInt8] { message(device: device, feature: feature, function: 1, [i]) }
    /// Sends a button to Scurry and not to macOS, with the movement while it's held, or gives it back.
    public static func divert(_ control: UInt16, _ on: Bool, moves: Bool, feature: UInt8, device: UInt8) -> [UInt8] {
        message(device: device, feature: feature, function: 3, [UInt8(control >> 8), UInt8(control & 0xFF), (on ? 0x03 : 0x02) | (moves ? (on ? 0x30 : 0x20) : 0)])
    }
    public static func setDPI(_ dpi: Int, feature: UInt8, device: UInt8) -> [UInt8] { message(device: device, feature: feature, function: 3, [0, UInt8(dpi >> 8 & 0xFF), UInt8(dpi & 0xFF)]) }
    public static func divertThumb(_ on: Bool, feature: UInt8, device: UInt8) -> [UInt8] { message(device: device, feature: feature, function: 2, [on ? 1 : 0, 0]) }

    public struct Reply: Equatable, Sendable {
        public var device: UInt8, feature: UInt8, function: UInt8, isMine: Bool, isError: Bool, values: [UInt8]
        /// Short and long reports. Anything else isn't for us.
        public init?(_ b: [UInt8]) {
            guard b.count >= 7, b[0] == 0x10 || b[0] == 0x11 else { return nil }
            device = b[1]
            // An error names the message it's about.
            if b[2] == 0xFF || b[2] == 0x8F { isError = true; feature = b[3]; function = b[4] >> 4; isMine = b[4] & 0x0F == HIDPP.mine; values = [b[5]] }
            else { isError = false; feature = b[2]; function = b[3] >> 4; isMine = b[3] & 0x0F == HIDPP.mine; values = Array(b[4...]) }
        }
        /// Whether this answers a message that was sent.
        public func answers(_ m: [UInt8]) -> Bool { m.count > 3 && isMine && device == m[1] && feature == m[2] && function == m[3] >> 4 }
    }
    /// The buttons down now, of those that were diverted.
    public static func pressed(_ v: [UInt8]) -> Set<UInt16> {
        Set(stride(from: 0, to: min(v.count - 1, 8), by: 2).map { UInt16(v[$0]) << 8 | UInt16(v[$0 + 1]) }.filter { $0 != 0 })
    }
    public static func movement(_ v: [UInt8]) -> (dx: Int, dy: Int)? { v.count >= 4 ? (signed(v[0], v[1]), signed(v[2], v[3])) : nil }
    public static func turn(_ v: [UInt8]) -> Int? { v.count >= 2 ? signed(v[0], v[1]) : nil }
    private static func signed(_ h: UInt8, _ l: UInt8) -> Int { Int(Int16(bitPattern: UInt16(h) << 8 | UInt16(l))) }

    /// The speeds a mouse offers: single values, or a lowest, a step and a highest.
    public static func speeds(_ v: [UInt8]) -> [Int] {
        var all: [Int] = [], i = 1, step: Int?
        while i + 1 < v.count {
            let n = Int(v[i]) << 8 | Int(v[i + 1]); i += 2
            if n == 0 { break }
            if n >= 0xE000 { step = n - 0xE000; continue }
            if let s = step, s > 0, let low = all.last, n > low { all += Array(stride(from: low + s, through: n, by: s)) } else { all.append(n) }
            step = nil
        }
        return Array(all.prefix(2000))
    }
}
