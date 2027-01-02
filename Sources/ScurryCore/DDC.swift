import Foundation

/// The messages monitors understand over their cable (DDC/CI). Nothing here touches hardware.
public enum DDC {
    public static let chip: UInt32 = 0x37, address: UInt32 = 0x51
    public static let replyLength = 11

    public enum Control: UInt8, CaseIterable, Codable, Sendable {
        case brightness = 0x10, contrast = 0x12, colourPreset = 0x14, red = 0x16, green = 0x18, blue = 0x1A
        case input = 0x60, volume = 0x62, mute = 0x8D
    }

    /// Where a control is, and the most it goes up to.
    public struct Value: Equatable, Sendable {
        public var now: Int, max: Int
        public init(now: Int, max: Int) { self.now = now; self.max = max }
        /// 0 to 1.
        public var level: Double { max > 0 ? min(Double(now) / Double(max), 1) : 0 }
        public func raw(_ level: Double) -> Int { Int((min(Swift.max(level.isFinite ? level : 0, 0), 1) * Double(max)).rounded()) }
    }

    private static func closed(_ body: [UInt8]) -> [UInt8] { body + [body.reduce(UInt8(chip << 1) ^ UInt8(address), ^)] }
    public static func set(_ control: Control, to value: Int) -> [UInt8] {
        let v = UInt16(clamping: value)
        return closed([0x84, 0x03, control.rawValue, UInt8(v >> 8), UInt8(v & 0xFF)])
    }
    /// Asks for a control's value. Monitors ignore it, and send back an empty reply, if the checksum leaves out the address.
    public static func get(_ control: Control) -> [UInt8] { closed([0x82, 0x01, control.rawValue]) }

    /// nil if the reply is empty, damaged, about something else, or says the monitor doesn't have this control.
    public static func read(_ reply: [UInt8], _ control: Control) -> Value? {
        guard reply.count >= replyLength, reply[1] == 0x88, reply[2] == 0x02, reply[3] == 0, reply[4] == control.rawValue,
              reply[..<10].reduce(0x50, ^) == reply[10] else { return nil }
        let most = Int(reply[6]) << 8 | Int(reply[7]), now = Int(reply[8]) << 8 | Int(reply[9])
        guard most > 0 || control == .input || control == .mute else { return nil }
        // Here 255 stands for muted, not for the loudest, so the volume really goes up to 100.
        if control == .volume, most >= 255, now <= 100 { return Value(now: now, max: 100) }
        return Value(now: now, max: most)
    }
}

/// Who made a monitor and which one it is, from the description it carries (EDID).
public struct MonitorID: Codable, Hashable, Sendable {
    public var vendor: UInt32, model: UInt32, serial: UInt32
    public init(vendor: UInt32, model: UInt32, serial: UInt32) { self.vendor = vendor; self.model = model; self.serial = serial }
}
public struct EDID: Equatable, Sendable {
    public var id: MonitorID, name: String?
    public init?(_ b: [UInt8]) {
        guard b.count >= 128, Array(b[0..<8]) == [0, 255, 255, 255, 255, 255, 255, 0], b[0..<128].reduce(0, &+) == 0 else { return nil }
        id = MonitorID(vendor: UInt32(b[8]) << 8 | UInt32(b[9]), model: UInt32(b[11]) << 8 | UInt32(b[10]),
                       serial: UInt32(b[15]) << 24 | UInt32(b[14]) << 16 | UInt32(b[13]) << 8 | UInt32(b[12]))
        for start in [54, 72, 90, 108] where b[start..<(start + 4)].elementsEqual([0, 0, 0, 0xFC]) {
            let text = b[(start + 5)..<(start + 18)].prefix { $0 != 0x0A }
            let s = String(decoding: text.filter { (32..<127).contains($0) }, as: UTF8.self).trimmingCharacters(in: .whitespaces)
            if !s.isEmpty { name = s }
        }
    }
    /// Pairs displays with cables. Two of the same monitor are told apart by their serial numbers, or else by their order.
    public static func match(_ displays: [MonitorID], cables: [MonitorID?]) -> [Int?] {
        var result = [Int?](repeating: nil, count: displays.count), free = Set(cables.indices)
        func take(_ same: (MonitorID, MonitorID?) -> Bool) {
            for d in displays.indices where result[d] == nil {
                if let c = free.sorted().first(where: { same(displays[d], cables[$0]) }) { result[d] = c; free.remove(c) }
            }
        }
        take { $0 == $1 }
        take { $0.vendor == $1?.vendor && $0.model == $1?.model }
        // A cable that wouldn't say, and only one display it could be.
        let left = displays.indices.filter { result[$0] == nil }
        if left.count == 1, free.count == 1, cables[free.first!] == nil { result[left[0]] = free.first }
        return result
    }
}

/// Changes waiting to go to one monitor. Only the newest value of each control is sent, and never too many a second:
/// a flood of changes has crashed Macs.
public struct ChangeQueue: Sendable {
    public static let spacing = 0.1
    private var waiting: [(DDC.Control, Int)] = []
    private var last = -Double.infinity
    public init() {}
    public var isEmpty: Bool { waiting.isEmpty }
    public mutating func put(_ c: DDC.Control, _ v: Int) {
        if let i = waiting.firstIndex(where: { $0.0 == c }) { waiting[i].1 = v } else { waiting.append((c, v)) }
    }
    /// How long until the next change may go. nil if nothing is waiting.
    public func wait(at now: Double) -> Double? { waiting.isEmpty ? nil : max(0, last + Self.spacing - now) }
    public mutating func take(at now: Double) -> (control: DDC.Control, value: Int)? {
        guard wait(at: now) == 0 else { return nil }
        last = now
        let next = waiting.removeFirst()
        return (next.0, next.1)
    }
    public mutating func clear() { waiting = [] }
    /// Everything still waiting, with `last` after it and in place of any older value, for when there's no time left.
    public mutating func finish(with last: [(DDC.Control, Int)]) -> [(DDC.Control, Int)] {
        defer { waiting = [] }
        return waiting.filter { w in !last.contains { $0.0 == w.0 } } + last
    }
}
