import Foundation

/// The keys held down with a button or the wheel.
public struct ModifierSet: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let shift = ModifierSet(rawValue: 1), control = ModifierSet(rawValue: 2), option = ModifierSet(rawValue: 4), command = ModifierSet(rawValue: 8)

    private static let pairs: [(ModifierSet, UInt64)] = [(.shift, KeyModifier.shift), (.control, KeyModifier.control), (.option, KeyModifier.option), (.command, KeyModifier.command)]
    /// From raw CGEventFlags. Caps Lock and the Fn key don't count.
    public init(flags: UInt64) { self = Self.pairs.reduce(into: []) { if flags & $1.1 != 0 { $0.insert($1.0) } } }
    public var flags: UInt64 { Self.pairs.reduce(0) { contains($1.0) ? $0 | $1.1 : $0 } }
}

public enum ModifierKey: String, Codable, CaseIterable, Hashable, Sendable {
    case shift, control, option, command
    public var set: ModifierSet {
        switch self { case .shift: .shift; case .control: .control; case .option: .option; case .command: .command }
    }
}

/// What holding a key does to the wheel.
public struct WheelKeys: Codable, Hashable, Sendable {
    public enum Use: CaseIterable, Sendable { case zoom, fast, precise, sideways }
    private var zoom: ModifierKey?, fast: ModifierKey?, precise: ModifierKey?
    /// Shift already does this in macOS.
    private var sideways: ModifierKey? = .shift
    public init() {}

    /// A key does one thing, so giving it to one use takes it from the others.
    public subscript(use: Use) -> ModifierKey? {
        get { switch use { case .zoom: zoom; case .fast: fast; case .precise: precise; case .sideways: sideways } }
        set {
            if let newValue { for other in Use.allCases where other != use && self[other] == newValue { put(nil, other) } }
            put(newValue, use)
        }
    }
    private mutating func put(_ key: ModifierKey?, _ use: Use) {
        switch use { case .zoom: zoom = key; case .fast: fast = key; case .precise: precise = key; case .sideways: sideways = key }
    }

    /// How to treat the wheel now. nil leaves it to macOS, which zooms the screen with Control.
    public func plan(held: ModifierSet, settings: ScrollSettings) -> WheelPlan? {
        func on(_ use: Use) -> Bool { self[use].map { held.isSuperset(of: $0.set) } ?? false }
        if held.contains(.control), !Use.allCases.contains(where: { self[$0] == .control }) { return nil }
        var p = WheelPlan(settings: settings)
        for use in Use.allCases where on(use) { p.used.formUnion(self[use]!.set) }
        p.zooms = on(.zoom); p.sideways = on(.sideways)
        if on(.fast) { p.settings.speed *= 3; p.settings.sideways?.speed *= 3 }
        if on(.precise) { p.settings.speed *= 0.3; p.settings.smoothness = 0.1; p.settings.adaptive = false; p.settings.sideways?.speed *= 0.3; p.settings.sideways?.smoothness = 0.1 }
        return p
    }
}

public struct WheelPlan: Equatable, Sendable {
    public var settings: ScrollSettings
    public var zooms = false, sideways = false
    /// The keys that did something here, which apps shouldn't also act on.
    public var used: ModifierSet = []
}
