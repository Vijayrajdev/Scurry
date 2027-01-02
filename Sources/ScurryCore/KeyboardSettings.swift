import Foundation

/// A model of keyboard. The one built into a MacBook is always the same one.
public struct KeyboardID: Codable, Hashable, Sendable {
    public var vendor: Int, product: Int, isBuiltIn: Bool
    public init(vendor: Int, product: Int, isBuiltIn: Bool = false) { self.vendor = isBuiltIn ? 0 : vendor; self.product = isBuiltIn ? 0 : product; self.isBuiltIn = isBuiltIn }
    public static let builtIn = KeyboardID(vendor: 0, product: 0, isBuiltIn: true)
}

/// Key changes for one keyboard. Nothing is changed on a keyboard that isn't in the list.
public struct KeyboardSettings: Codable, Hashable, Identifiable, Sendable {
    public var keyboard: KeyboardID
    public var name: String
    /// Alt and the Windows key trade places, so Command sits beside the space bar.
    public var swapsAlt = false
    /// F1 to F12 do what they do on a MacBook.
    public var mediaRow = false
    /// The key that opens Scurry's own layer while it's held.
    public var layerKey: Key?
    public var swaps: [KeySwap] = []
    /// The identifier of the layout or language to type with while this keyboard is connected.
    public var inputSource: String?
    public var id: KeyboardID { keyboard }
    public init(keyboard: KeyboardID, name: String) { self.keyboard = keyboard; self.name = name }

    /// Keys that make good layer keys: easy to hold, and rarely needed.
    public static let layerKeys: [Key] = [.capsLock, .rightOption, .rightCommand, .rightControl, .menu, .insert]
    /// The MacBook's top row. F5 and F6 stay as they are, because their keys there have no ordinary equivalent.
    static let row: [KeySwap] = [
        KeySwap(.f(1), .brightnessDown), KeySwap(.f(2), .brightnessUp), KeySwap(.f(3), .missionControl), KeySwap(.f(4), .spotlight),
        KeySwap(.f(7), .previousTrack), KeySwap(.f(8), .playPause), KeySwap(.f(9), .nextTrack), KeySwap(.f(10), .mute), KeySwap(.f(11), .volumeDown), KeySwap(.f(12), .volumeUp),
    ]
    static let altSwap = [KeySwap(.option, .command), KeySwap(.command, .option), KeySwap(.rightOption, .rightCommand), KeySwap(.rightCommand, .rightOption)]

    /// Everything together, one change for each key. The most particular choice wins.
    public var all: [KeySwap] {
        var map: [Key: Key] = [:]
        if swapsAlt { for s in Self.altSwap { map[s.from] = s.to } }
        if mediaRow { for s in Self.row { map[s.from] = s.to } }
        for s in swaps { map[s.from] = s.to }
        if let layerKey { map[layerKey] = .spare }
        return map.filter { $0.key != $0.value }.map { KeySwap($0.key, $0.value) }.sorted { $0.from.rawValue < $1.from.rawValue }
    }
    public var isEmpty: Bool { all.isEmpty }
}

/// A key or combination that runs an action.
public struct KeyShortcut: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var combo: KeyCombo
    public var action: Action
    /// What holding the keys does instead. nil means there's no difference.
    public var held: Action?
    /// Only while this app is in front. nil is every app.
    public var bundleID: String?
    public init(_ combo: KeyCombo, _ action: Action, bundleID: String? = nil) { self.combo = combo; self.action = action; self.bundleID = bundleID }
}

extension KeyCombo {
    /// Modifiers that count, as raw CGEventFlags.
    public var plain: KeyStroke { KeyStroke(keyCode: keyCode, modifiers: ModifierSet(flags: modifiers).flags) }
    /// Keys nobody types with, which can work without a modifier: F1 to F20 and the extra keys on a PC keyboard.
    public static let free: Set<UInt16> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 80, 90, 114, 110, 115, 119, 116, 121]
    /// Anything else needs ⌘, ⌃ or ⌥, or it would stop a key from typing.
    public var canBeShortcut: Bool { Self.free.contains(keyCode) || !ModifierSet(flags: modifiers).isDisjoint(with: [.command, .control, .option]) }
}

public struct KeyboardConfig: Codable, Equatable, Sendable {
    public var isOn = true
    public var keyboards: [KeyboardSettings] = []
    public var shortcuts: [KeyShortcut] = []
    /// Home and End go to the start and end of the line, as they do in Windows.
    public var lineKeys = false
    /// ⌘Q has to be held.
    public var holdToQuit = false
    /// While the layer key is held, H, J, K and L are arrow keys.
    public var layerArrows = true
    /// What other keys do while the layer key is held. Modifiers don't count here.
    public var layer: [KeyShortcut] = []
    /// Holding the layer key shows what it can do.
    public var showsGuide = true
    /// What a quick tap of the layer key does. nil is nothing.
    public var tapped: Action?
    /// Pressed first, for shortcuts made of two presses.
    public var starter: KeyCombo?
    /// What the second press does, after the starter. Modifiers don't count here.
    public var sequences: [KeyShortcut] = []
    public var snippets: [Snippet] = []
    public init() {}

    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        isOn = try c.decodeIfPresent(Bool.self, forKey: .isOn) ?? true
        keyboards = try c.decodeIfPresent([KeyboardSettings].self, forKey: .keyboards) ?? []
        shortcuts = try c.decodeIfPresent([KeyShortcut].self, forKey: .shortcuts) ?? []
        lineKeys = try c.decodeIfPresent(Bool.self, forKey: .lineKeys) ?? false
        holdToQuit = try c.decodeIfPresent(Bool.self, forKey: .holdToQuit) ?? false
        layerArrows = try c.decodeIfPresent(Bool.self, forKey: .layerArrows) ?? true
        layer = try c.decodeIfPresent([KeyShortcut].self, forKey: .layer) ?? []
        showsGuide = try c.decodeIfPresent(Bool.self, forKey: .showsGuide) ?? true
        tapped = try c.decodeIfPresent(Action.self, forKey: .tapped)
        starter = try c.decodeIfPresent(KeyCombo.self, forKey: .starter)
        sequences = try c.decodeIfPresent([KeyShortcut].self, forKey: .sequences) ?? []
        snippets = try c.decodeIfPresent([Snippet].self, forKey: .snippets) ?? []
    }

    public static let limit = 200

    public subscript(keyboard: KeyboardID, name: String) -> KeyboardSettings {
        get { keyboards.first { $0.keyboard == keyboard } ?? KeyboardSettings(keyboard: keyboard, name: name) }
        set {
            if let i = keyboards.firstIndex(where: { $0.keyboard == keyboard }) { keyboards[i] = newValue } else { keyboards.append(newValue) }
            keyboards.removeAll { $0 == KeyboardSettings(keyboard: $0.keyboard, name: $0.name) }
        }
    }
    public func swaps(for keyboard: KeyboardID) -> [KeySwap] { isOn ? keyboards.first { $0.keyboard == keyboard }?.all ?? [] : [] }
    public var usesLayer: Bool { isOn && keyboards.contains { $0.layerKey != nil } }

    /// The shortcuts to ask macOS for while an app is in front. One for that app wins over one for every app.
    public func active(in app: String?) -> [KeyShortcut] {
        guard isOn else { return [] }
        var found: [KeyStroke: KeyShortcut] = [:]
        if lineKeys, !Self.keepsHome(app) { for s in Self.lineShortcuts { found[s.combo.plain] = s } }
        for s in shortcuts where s.bundleID == nil && s.combo.canBeShortcut { found[s.combo.plain] = s }
        if let app { for s in shortcuts where s.bundleID == app && s.combo.canBeShortcut { found[s.combo.plain] = s } }
        return found.values.filter { $0.action != .passThrough }.sorted { ($0.combo.keyCode, $0.combo.modifiers) < ($1.combo.keyCode, $1.combo.modifiers) }
    }

    /// The second presses to ask for after the starter. Escape always stops waiting, so it can't be one of them.
    public var sequenceKeys: [KeyShortcut] {
        guard isOn else { return [] }
        var found: [UInt16: KeyShortcut] = [:]
        for s in sequences where s.combo.keyCode != 53 && s.combo.keyCode != 79 { found[s.combo.keyCode] = s }
        return found.values.sorted { $0.combo.keyCode < $1.combo.keyCode }
    }
    /// The starter, if it's any use.
    public var activeStarter: KeyCombo? { isOn && !sequenceKeys.isEmpty ? starter.flatMap { $0.canBeShortcut ? $0 : nil } : nil }
    /// How long the second press can take.
    public static let sequenceTime = 1.5

    /// Home and End, alone and with Shift to select.
    static let lineShortcuts: [KeyShortcut] = [(115, 123, "⌘←"), (119, 124, "⌘→")].flatMap { from, to, label in
        [0, KeyModifier.shift].map { KeyShortcut(KeyCombo(keyCode: from, modifiers: $0, label: from == 115 ? "Home" : "End"), .key(KeyCombo(keyCode: to, modifiers: KeyModifier.command | $0, label: label))) }
    }
    /// Terminals use Home and End themselves, and another computer expects the keys as they are.
    static func keepsHome(_ app: String?) -> Bool {
        guard let app else { return false }
        return OtherApps.terminals.contains(app) || OtherApps.showsAnotherComputer(app)
    }

    /// H, J, K and L as arrows, with the keys people hold along with arrows.
    public static let arrows: [UInt16: KeyCombo] = [4: KeyCombo(keyCode: 123, modifiers: 0, label: "←"), 38: KeyCombo(keyCode: 125, modifiers: 0, label: "↓"), 40: KeyCombo(keyCode: 126, modifiers: 0, label: "↑"), 37: KeyCombo(keyCode: 124, modifiers: 0, label: "→")]
    public static let arrowModifiers: [UInt64] = [0, KeyModifier.shift, KeyModifier.option, KeyModifier.command, KeyModifier.shift | KeyModifier.option, KeyModifier.shift | KeyModifier.command]

    /// What to ask for while the layer key is down. A key someone chose wins over an arrow.
    public var layerShortcuts: [KeyShortcut] {
        guard isOn else { return [] }
        var found: [KeyStroke: KeyShortcut] = [:]
        if layerArrows {
            for (key, arrow) in Self.arrows { for m in Self.arrowModifiers { found[KeyStroke(keyCode: key, modifiers: m)] = KeyShortcut(KeyCombo(keyCode: key, modifiers: m, label: ""), .key(KeyCombo(keyCode: arrow.keyCode, modifiers: m, label: arrow.label))) } }
        }
        for s in layer where s.combo.keyCode != 79 { found[KeyStroke(keyCode: s.combo.keyCode)] = s }
        return Array(found.values)
    }

    /// Windows to the sides and corners, on ⌃⌥ with the arrows and U, I, J, K.
    public static let windowSet: [KeyShortcut] = {
        let m = KeyModifier.control | KeyModifier.option
        return [(123, "←", SnapPosition.leftHalf), (124, "→", .rightHalf), (126, "↑", .maximize), (125, "↓", .restore), (32, "U", .topLeft), (34, "I", .topRight), (38, "J", .bottomLeft), (40, "K", .bottomRight), (8, "C", .center)]
            .map { KeyShortcut(KeyCombo(keyCode: $0, modifiers: m, label: "⌃⌥" + $1), .snap($2)) }
    }()

    /// Why a shortcut can't work, or nil.
    public enum Conflict: Equatable, Sendable { case needsModifier, taken, pressesItself }
    /// `extra` is the shortcuts an action presses itself, such as ⌘C for Copy.
    public func conflict(_ s: KeyShortcut) -> Conflict? {
        if !s.combo.canBeShortcut { return .needsModifier }
        if shortcuts.contains(where: { $0.id != s.id && $0.combo.plain == s.combo.plain && $0.bundleID == s.bundleID }) { return .taken }
        if s.action.presses(s.combo.plain) || s.held?.presses(s.combo.plain) == true { return .pressesItself }
        if let starter, starter.plain == s.combo.plain { return .taken }
        return nil
    }

    /// Settings from a file: known keys, safe swaps and a sensible number of shortcuts.
    public func sanitized() -> KeyboardConfig {
        var c = self
        c.keyboards = c.keyboards.prefix(50).map { k in
            var k = k
            k.swaps = k.swaps.filter { Key.sources.contains($0.from) && Key.targets.contains($0.to) }
            if let l = k.layerKey, !KeyboardSettings.layerKeys.contains(l) { k.layerKey = nil }
            if !KeySafety.missing(after: k.all).isEmpty { k.swaps = [] }
            if !KeySafety.missing(after: k.all).isEmpty { k.layerKey = nil }
            return k
        }
        var seen = Set<KeyboardID>()
        c.keyboards = c.keyboards.filter { seen.insert($0.keyboard).inserted }
        c.shortcuts = Array(c.shortcuts.filter { $0.combo.canBeShortcut && !$0.action.presses($0.combo.plain) }.prefix(Self.limit))
        for i in c.shortcuts.indices { if let h = c.shortcuts[i].held, h.presses(c.shortcuts[i].combo.plain) { c.shortcuts[i].held = nil } }
        c.layer = Array(c.layer.prefix(Self.limit))
        c.sequences = Array(c.sequences.prefix(Self.limit))
        if let s = c.starter, !s.canBeShortcut { c.starter = nil }
        c.snippets = c.snippets.prefix(Self.limit).map { var s = $0; s.text = String(s.text.prefix(Typing.limit)); s.name = String(s.name.prefix(80)); return s }
        return c
    }
}

extension Action {
    /// Whether this action presses the keys given, which would set the same shortcut off again and again.
    public func presses(_ stroke: KeyStroke) -> Bool {
        switch self {
        case .key(let k): return k.plain == stroke
        case .macro(let steps): return steps.contains { $0.action.presses(stroke) }
        case .system(let a):
            guard let s = a.shortcut, s.modifiers == stroke.modifiers else { return false }
            switch s.key {
            case .position(let p): return p == stroke.keyCode
            case .character(let c): return Key.at(stroke.keyCode)?.name.lowercased() == String(c)
            }
        default: return false
        }
    }
}
