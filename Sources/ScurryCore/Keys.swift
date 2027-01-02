import Foundation

/// A key by the number keyboards themselves use: HID page 7, unless the top bits name another page.
public struct Key: RawRepresentable, Codable, Hashable, Sendable {
    public var rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
    public init(from d: Decoder) throws { rawValue = try d.singleValueContainer().decode(UInt64.self) }
    public func encode(to e: Encoder) throws { var c = e.singleValueContainer(); try c.encode(rawValue) }
    /// An ordinary key.
    public init(_ usage: UInt64) { rawValue = 0x7_0000_0000 | usage }

    public static let capsLock = Key(0x39), escape = Key(0x29), returnKey = Key(0x28), delete = Key(0x2A), tab = Key(0x2B), space = Key(0x2C)
    public static let control = Key(0xE0), shift = Key(0xE1), option = Key(0xE2), command = Key(0xE3)
    public static let rightControl = Key(0xE4), rightShift = Key(0xE5), rightOption = Key(0xE6), rightCommand = Key(0xE7)
    public static let forwardDelete = Key(0x4C), insert = Key(0x49), home = Key(0x4A), end = Key(0x4D), pageUp = Key(0x4B), pageDown = Key(0x4E)
    public static let printScreen = Key(0x46), scrollLock = Key(0x47), pause = Key(0x48), menu = Key(0x65), numLock = Key(0x53), grave = Key(0x35)
    /// A key no keyboard has, which Scurry asks macOS about while a layer key is held.
    public static let spare = Key(0x6D)
    public static func f(_ n: Int) -> Key { n <= 12 ? Key(0x39 + UInt64(n)) : Key(0x68 + UInt64(n - 13)) }
    public static let letters = (0x04...0x1D).map { Key($0) }, digits = (0x1E...0x27).map { Key($0) }

    // What a Mac keyboard's own top row sends.
    public static let brightnessDown = Key(rawValue: 0xC_0000_0070), brightnessUp = Key(rawValue: 0xC_0000_006F)
    public static let missionControl = Key(rawValue: 0xFF01_0000_0010), spotlight = Key(rawValue: 0xC_0000_0221)
    public static let previousTrack = Key(rawValue: 0xC_0000_00B6), playPause = Key(rawValue: 0xC_0000_00CD), nextTrack = Key(rawValue: 0xC_0000_00B5)
    public static let mute = Key(rawValue: 0xC_0000_00E2), volumeDown = Key(rawValue: 0xC_0000_00EA), volumeUp = Key(rawValue: 0xC_0000_00E9)
    /// Does nothing at all.
    public static let nothing = Key(0)

    public var name: String {
        if let n = Self.names[self] { return n }
        if let i = Self.letters.firstIndex(of: self) { return String(UnicodeScalar(UInt8(65 + i))) }
        if let i = Self.digits.firstIndex(of: self) { return "\((i + 1) % 10)" }
        for n in 1...20 where Key.f(n) == self { return "F\(n)" }
        return "Key \(rawValue & 0xFFFF)"
    }
    private static let names: [Key: String] = [
        capsLock: "Caps Lock", escape: "Escape", returnKey: "Return", delete: "Delete", tab: "Tab", space: "Space",
        control: "Left Control", shift: "Left Shift", option: "Left Option (Alt)", command: "Left Command (Windows)",
        rightControl: "Right Control", rightShift: "Right Shift", rightOption: "Right Option (Alt)", rightCommand: "Right Command (Windows)",
        forwardDelete: "Forward Delete", insert: "Insert", home: "Home", end: "End", pageUp: "Page Up", pageDown: "Page Down",
        printScreen: "Print Screen", scrollLock: "Scroll Lock", pause: "Pause", menu: "Menu", numLock: "Num Lock", grave: "` and ~",
        Key(0x2D): "- and _", Key(0x2E): "= and +", Key(0x2F): "[", Key(0x30): "]", Key(0x31): "\\", Key(0x33): ";", Key(0x34): "'",
        Key(0x36): ",", Key(0x37): ".", Key(0x38): "/", Key(0x4F): L("Right arrow"), Key(0x50): L("Left arrow"), Key(0x51): L("Down arrow"), Key(0x52): L("Up arrow"),
        brightnessDown: L("Brightness down"), brightnessUp: L("Brightness up"), missionControl: L("Mission Control"), spotlight: L("Spotlight"),
        previousTrack: L("Previous track"), playPause: L("Play or pause"), nextTrack: L("Next track"), mute: L("Mute"), volumeDown: L("Volume down"), volumeUp: L("Volume up"),
        nothing: L("Nothing"),
    ]

    /// Keys people can change, and what they can become, in the order menus show them.
    public static let groups: [(name: String, keys: [Key])] = [
        (L("Modifier keys"), [capsLock, control, option, command, shift, rightControl, rightOption, rightCommand, rightShift]),
        (L("Editing"), [escape, tab, returnKey, delete, forwardDelete, space]),
        (L("Moving"), [home, end, pageUp, pageDown, Key(0x50), Key(0x4F), Key(0x52), Key(0x51)]),
        (L("Extra"), [insert, printScreen, scrollLock, pause, menu, numLock]),
        ("F keys", (1...12).map(f)),
        (L("Letters"), letters),
        (L("Numbers and signs"), digits + [0x35, 0x2D, 0x2E, 0x2F, 0x30, 0x31, 0x33, 0x34, 0x36, 0x37, 0x38].map { Key($0) }),
    ]
    public static let media = [brightnessDown, brightnessUp, missionControl, spotlight, previousTrack, playPause, nextTrack, mute, volumeDown, volumeUp]
    public static let sources = Set(groups.flatMap(\.keys))
    public static let targets = sources.union(media).union([nothing])

    /// The key behind a Mac key code, for recording and the key tester.
    public static func at(_ keyCode: UInt16) -> Key? { codes[keyCode] }
    private static let codes: [UInt16: Key] = {
        // Letters A to Z, then 1 to 0, by Mac key code.
        let l: [UInt16] = [0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6], d: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29]
        let f: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
        var m: [UInt16: Key] = [57: capsLock, 53: escape, 36: returnKey, 51: delete, 48: tab, 49: space, 59: control, 56: shift, 58: option, 55: command, 62: rightControl, 60: rightShift,
                                61: rightOption, 54: rightCommand, 117: forwardDelete, 114: insert, 115: home, 119: end, 116: pageUp, 121: pageDown, 105: printScreen, 107: scrollLock, 113: pause, 110: menu,
                                71: numLock, 50: grave, 27: Key(0x2D), 24: Key(0x2E), 33: Key(0x2F), 30: Key(0x30), 42: Key(0x31), 41: Key(0x33), 39: Key(0x34), 43: Key(0x36), 47: Key(0x37), 44: Key(0x38),
                                124: Key(0x4F), 123: Key(0x50), 125: Key(0x51), 126: Key(0x52), 79: spare]
        for (i, c) in l.enumerated() { m[c] = letters[i] }
        for (i, c) in d.enumerated() { m[c] = digits[i] }
        for (i, c) in f.enumerated() { m[c] = Key.f(i + 1) }
        return m
    }()
}

/// One key that acts as another.
public struct KeySwap: Codable, Hashable, Sendable {
    public var from: Key, to: Key
    public init(_ from: Key, _ to: Key) { self.from = from; self.to = to }
}

public enum KeySafety {
    /// Without these, a Mac is hard to use or even to unlock.
    static let needed: [(name: String, anyOf: [Key])] = [
        ("Command", [.command, .rightCommand]), ("Shift", [.shift, .rightShift]), ("Return", [.returnKey]), ("Delete", [.delete]), ("Escape", [.escape]), ("Space", [.space]),
    ] + (Key.letters + Key.digits).map { ($0.name, [$0]) }

    /// The needed keys a keyboard wouldn't have any more. Changes are only allowed while this is empty.
    public static func missing(after swaps: [KeySwap]) -> [String] {
        let map = Dictionary(swaps.map { ($0.from, $0.to) }, uniquingKeysWith: { $1 })
        let sent = Set(Key.sources.map { map[$0] ?? $0 })
        return needed.filter { !$0.anyOf.contains(where: sent.contains) }.map(\.name)
    }
    /// Worth asking "Keep these keys?", because a mistake could make typing hard.
    public static func isRisky(_ swaps: [KeySwap]) -> Bool {
        let careful = Set(Key.letters + Key.digits + [.returnKey, .delete, .space, .escape, .shift, .rightShift, .tab, .command, .rightCommand])
        return swaps.contains { careful.contains($0.from) && $0.from != $0.to }
    }
    /// Passwords are typed with these, and the lock screen may still have them changed.
    public static func changesPasswords(_ swaps: [KeySwap]) -> Bool {
        let typed = Set(Key.letters + Key.digits + (0x2D...0x38).map { Key($0) })
        return swaps.contains { typed.contains($0.from) && $0.from != $0.to }
    }
}

/// What Scurry changed on one keyboard, so exactly that can be undone, even after a crash.
public struct SwapRecord: Codable, Equatable, Sendable {
    public var keyboard: KeyboardID
    public var ours: [KeySwap] = []
    /// Another app's changes to the same keys, which Scurry's took the place of.
    public var replaced: [KeySwap] = []
    public init(keyboard: KeyboardID) { self.keyboard = keyboard }

    /// The list to give macOS so that `wanted` applies, along with everything that isn't Scurry's.
    public mutating func list(wanted: [KeySwap], current: [KeySwap]) -> [KeySwap] {
        var others = current
        for s in ours where others.contains(s) {
            others.removeAll { $0 == s }
            if let old = replaced.first(where: { $0.from == s.from }) { others.append(old) }
        }
        let keys = Set(wanted.map(\.from))
        replaced = others.filter { keys.contains($0.from) }
        ours = wanted
        return others.filter { !keys.contains($0.from) } + wanted
    }
}
