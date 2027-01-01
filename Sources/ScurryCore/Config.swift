import Foundation

public struct KeyCombo: Codable, Hashable, Sendable {
    public var keyCode: UInt16
    /// Raw CGEventFlags, limited to shift/control/option/command.
    public var modifiers: UInt64
    public var label: String
    public init(keyCode: UInt16, modifiers: UInt64, label: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.label = label
    }
}

public enum SystemAction: String, Codable, CaseIterable, Sendable {
    case back, forward, missionControl, appExpose, spaceLeft, spaceRight, showDesktop, spotlight
    case copy, paste, undo, newTab, closeTab, reopenTab, screenshot, screenshotToolbar, lockScreen
    case playPause, nextTrack, previousTrack, volumeUp, volumeDown, mute
    case zoomIn, zoomOut, zoomReset, cut, redo, selectAll, emoji, lookUp
    case nextTab, previousTab, reload, closeWindow, minimize, hideApp, quitApp, previousApp, appLauncher
    case middleClick, button4Click, button5Click, brightnessUp, brightnessDown, sleepDisplay
}

public struct MacroStep: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var action: Action
    /// Pause after this step, before the next one.
    public var delayMs: Int
    public init(action: Action, delayMs: Int = 100) { self.action = action; self.delayMs = delayMs }
}

public enum Action: Codable, Hashable, Sendable {
    case disabled
    /// Set for an app, this gives it the whole button back, as if Scurry weren't there.
    case passThrough
    case key(KeyCombo)
    case system(SystemAction)
    case snap(SnapPosition)
    case openApp(path: String)
    case shortcut(name: String)
    case macro([MacroStep])

    /// Whether to act again for each further step of a drag or the wheel. Volume and zoom do. Moving between
    /// tabs does for the wheel, where one notch is one tab, but a drag would race through them.
    public func repeats(for trigger: Trigger) -> Bool {
        switch self {
        case .system(.volumeUp), .system(.volumeDown), .system(.zoomIn), .system(.zoomOut), .system(.brightnessUp), .system(.brightnessDown): true
        case .system(.nextTab), .system(.previousTab), .system(.undo), .system(.redo), .key: !Trigger.drags.contains(trigger)
        default: false
        }
    }
}

public enum Trigger: String, Codable, CaseIterable, Sendable {
    case click, doubleClick, hold, dragLeft, dragRight, dragUp, dragDown
    /// While the button is held: turning the wheel, or pressing another button.
    case scrollUp, scrollDown, withMiddle, withButton4, withButton5
    /// Only for the wheel, which some mice let you push sideways.
    case tiltLeft, tiltRight
    public static let drags: Set<Trigger> = [.dragLeft, .dragRight, .dragUp, .dragDown]
    public static let wheel: Set<Trigger> = [.scrollUp, .scrollDown]
    public static let tilts: Set<Trigger> = [.tiltLeft, .tiltRight]
    /// Pressing this button as well.
    public static func with(_ button: Int) -> Trigger? {
        switch button { case 2: .withMiddle; case 3: .withButton4; case 4: .withButton5; default: nil }
    }
}

public struct Mapping: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    /// CGEvent button number: 2 = middle, 3 and up = side buttons. 0/1 (left/right) are never remapped.
    public var button: Int
    public var trigger: Trigger
    public var action: Action
    /// Keys to hold down as well. Optional, so older files still load.
    private var modifiers: ModifierSet?
    public var held: ModifierSet { modifiers ?? [] }
    public init(button: Int, trigger: Trigger, action: Action, held: ModifierSet = []) {
        self.button = button; self.trigger = trigger; self.action = action; modifiers = held.isEmpty ? nil : held
    }
}

public struct ScrollSettings: Codable, Hashable, Sendable {
    public var smooth = true
    public var reverse = false
    /// 0.25...4
    public var speed = 1.0
    /// 0 (stops quickly) ... 1 (long glide)
    public var smoothness = 0.55
    /// Slow turns move precisely and quick flicks travel further.
    public var adaptive = true
    /// Report motion like a Magic Mouse, so pages stretch at the edge and pull to refresh works.
    public var edgeBounce = true
    public init() {}
    public init(speed: Double, smoothness: Double, adaptive: Bool) {
        self.speed = speed; self.smoothness = smoothness; self.adaptive = adaptive
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        smooth = try c.decodeIfPresent(Bool.self, forKey: .smooth) ?? true
        reverse = try c.decodeIfPresent(Bool.self, forKey: .reverse) ?? false
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        smoothness = try c.decodeIfPresent(Double.self, forKey: .smoothness) ?? 0.55
        adaptive = try c.decodeIfPresent(Bool.self, forKey: .adaptive) ?? true
        edgeBounce = try c.decodeIfPresent(Bool.self, forKey: .edgeBounce) ?? true
        // Files from before presets existed: move the untouched old default to the new one.
        if !c.contains(.adaptive), smoothness == 0.4 { smoothness = 0.55 }
    }
}

public enum ScrollPreset: String, CaseIterable, Sendable {
    case trackpad, reading, precise, fast
    public var settings: ScrollSettings {
        switch self {
        case .trackpad: ScrollSettings()
        case .reading: ScrollSettings(speed: 0.75, smoothness: 0.9, adaptive: false)
        case .precise: ScrollSettings(speed: 0.6, smoothness: 0.1, adaptive: false)
        case .fast: ScrollSettings(speed: 2, smoothness: 0.6, adaptive: true)
        }
    }
    /// Keeps the wheel direction and edge bounce, which are separate choices.
    public func applied(to old: ScrollSettings) -> ScrollSettings { var s = settings; s.reverse = old.reverse; s.edgeBounce = old.edgeBounce; return s }
    public static func matching(_ s: ScrollSettings) -> ScrollPreset? { allCases.first { $0.applied(to: s) == s } }
}

/// Ready-made meanings for holding a button and dragging.
public enum DragSet: String, CaseIterable, Sendable {
    case pages, spaces, windows, media, off
    /// The ones to pick from. "Off" is a switch instead.
    public static let choices: [DragSet] = [.pages, .spaces, .windows, .media]
    public var actions: [Trigger: Action] {
        switch self {
        // The same directions as swiping on a trackpad.
        case .pages: [.dragRight: .system(.back), .dragLeft: .system(.forward)]
        case .spaces: [.dragLeft: .system(.spaceRight), .dragRight: .system(.spaceLeft), .dragUp: .system(.missionControl), .dragDown: .system(.appExpose)]
        case .windows: [.dragLeft: .snap(.leftHalf), .dragRight: .snap(.rightHalf), .dragUp: .snap(.maximize), .dragDown: .snap(.center)]
        case .media: [.dragLeft: .system(.previousTrack), .dragRight: .system(.nextTrack), .dragUp: .system(.volumeUp), .dragDown: .system(.volumeDown)]
        case .off: [:]
        }
    }
    /// nil means a custom mix.
    public static func matching(_ actions: [Trigger: Action]) -> DragSet? {
        let drags = actions.filter { Trigger.drags.contains($0.key) && $0.value != .disabled }
        return allCases.first { $0.actions == drags }
    }
}

/// Ready-made meanings for holding a button and turning the wheel.
public enum WheelSet: String, CaseIterable, Sendable {
    case off, volume, zoom, tabs
    public var actions: [Trigger: Action] {
        switch self {
        case .off: [:]
        case .volume: [.scrollUp: .system(.volumeUp), .scrollDown: .system(.volumeDown)]
        case .zoom: [.scrollUp: .system(.zoomIn), .scrollDown: .system(.zoomOut)]
        case .tabs: [.scrollUp: .system(.previousTab), .scrollDown: .system(.nextTab)]
        }
    }
    /// nil means a custom mix.
    public static func matching(_ actions: [Trigger: Action]) -> WheelSet? {
        let wheel = actions.filter { Trigger.wheel.contains($0.key) && $0.value != .disabled }
        return allCases.first { $0.actions == wheel }
    }
}

/// How easily gestures start.
public struct GestureSettings: Codable, Hashable, Sendable {
    public static let dragRange = 10.0...150.0, holdRange = 0.15...1.0, doubleClickRange = 0.15...0.6
    /// Points to move before a press becomes a drag.
    public var dragDistance = 40.0 { didSet { dragDistance = Self.clamp(dragDistance, Self.dragRange, 40) } }
    /// Seconds to press before it counts as holding.
    public var holdTime = 0.35 { didSet { holdTime = Self.clamp(holdTime, Self.holdRange, 0.35) } }
    /// Seconds to wait for a second click. A button with a double-click action waits this long before its click acts,
    /// so it's shorter than macOS's own half second.
    public var doubleClickTime = 0.25 { didSet { doubleClickTime = Self.clamp(doubleClickTime, Self.doubleClickRange, 0.25) } }
    public init() {}
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        doubleClickTime = Self.clamp(try c.decodeIfPresent(Double.self, forKey: .doubleClickTime) ?? 0.25, Self.doubleClickRange, 0.25)
        dragDistance = Self.clamp(try c.decodeIfPresent(Double.self, forKey: .dragDistance) ?? 40, Self.dragRange, 40)
        holdTime = Self.clamp(try c.decodeIfPresent(Double.self, forKey: .holdTime) ?? 0.35, Self.holdRange, 0.35)
    }
    private static func clamp(_ v: Double, _ r: ClosedRange<Double>, _ usual: Double) -> Double { v.isFinite ? min(max(v, r.lowerBound), r.upperBound) : usual }
}

public struct Profile: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    /// nil for the default profile.
    public var bundleID: String?
    /// nil means "same as default".
    public var scroll: ScrollSettings?
    public var mappings: [Mapping]
    /// True turns off buttons and scrolling in this app. Optional, so older files still load.
    public var turnedOff: Bool?
    public var isOff: Bool { get { turnedOff == true } set { turnedOff = newValue ? true : nil } }
    public init(name: String, bundleID: String? = nil, scroll: ScrollSettings? = nil, mappings: [Mapping] = []) {
        self.name = name; self.bundleID = bundleID; self.scroll = scroll; self.mappings = mappings
    }
    public func usesNormally(_ button: Int) -> Bool { mappings.contains { $0.button == button && $0.action == .passThrough } }
    /// Changes what a button does. nil goes back to All apps. Using the button normally covers every trigger, so it replaces the others.
    public mutating func set(_ changes: [Trigger: Action?], button: Int, held: ModifierSet = []) {
        let normal = changes.values.contains(.passThrough)
        mappings.removeAll { $0.button == button && (normal || $0.action == .passThrough || ($0.held == held && changes.keys.contains($0.trigger))) }
        if normal { mappings.append(Mapping(button: button, trigger: .click, action: .passThrough)); return }
        for t in Trigger.allCases { if let change = changes[t], let action = change { mappings.append(Mapping(button: button, trigger: t, action: action, held: held)) } }
    }
    /// What this profile itself sets for a button with exactly these keys held.
    public func actions(for button: Int, held: ModifierSet = []) -> [Trigger: Action] {
        Dictionary(mappings.filter { $0.button == button && $0.held == held }.map { ($0.trigger, $0.action) }, uniquingKeysWith: { $1 })
    }
    /// Replaces what holding and dragging this button does. Its clicks stay as they are.
    public mutating func setDrags(_ set: DragSet, button: Int) {
        mappings.removeAll { $0.button == button && $0.held.isEmpty && Trigger.drags.contains($0.trigger) }
        for t in Trigger.allCases { if let a = set.actions[t] { mappings.append(Mapping(button: button, trigger: t, action: a)) } }
    }
}

/// The settings in effect for one app, flattened for fast lookup on the input thread.
public struct ResolvedProfile: Equatable, Sendable {
    public var scroll = ScrollSettings()
    public var buttons: [Int: [Trigger: Action]] = [:]
    /// Kept apart from the buttons, so tilting doesn't change how pressing the wheel works.
    public var tilts: [Trigger: Action] = [:]
    public var timing = GestureTiming()
    /// Changes to the buttons and tilts while keys are held.
    var layers: [ModifierSet: [Int: [Trigger: Action]]] = [:]
    /// Buttons this app wants for itself.
    public var leavesAlone: Set<Int> = []
    public private(set) var isOff = false
    public init() {}

    /// Anything not set for the held keys does what it does without them. nil if the button has nothing to do.
    public func actions(for button: Int, held: ModifierSet) -> [Trigger: Action]? {
        let usual = buttons[button], extra = (layers[held]?[button] ?? [:]).filter { !Trigger.tilts.contains($0.key) }
        return extra.isEmpty ? usual : (usual ?? [:]).merging(extra) { $1 }
    }
    public func tiltActions(held: ModifierSet) -> [Trigger: Action] {
        tilts.merging((layers[held]?[2] ?? [:]).filter { Trigger.tilts.contains($0.key) }) { $1 }
    }
    /// Leaves every button and wheel event as it came.
    public static let off: ResolvedProfile = {
        var p = ResolvedProfile()
        p.scroll.smooth = false; p.scroll.reverse = false; p.scroll.speed = 1
        p.isOff = true
        return p
    }()
}

/// Converts between macOS's tracking-speed number and how fast the pointer really moves.
/// 1 is the fastest setting in System Settings (3). Measured from the curves macOS builds: from
/// speed 1 upwards, every 4 steps add one whole multiple, well past where System Settings stops.
public enum PointerGain {
    public static let range = 0.3...5.0
    public static func speed(_ multiple: Double) -> Double { max(4 * multiple - 1, 0.1) }
    public static func multiple(_ speed: Double) -> Double { (speed + 1) / 4 }
}

public struct AppConfig: Codable, Equatable, Sendable {
    public var version = 1
    public var defaultProfile: Profile
    public var appProfiles: [Profile] = []
    /// Tracking speed on the scale macOS uses. nil leaves the choice to System Settings.
    public var pointerSpeed: Double?
    /// nil means the usual feel. Optional, so older files still load.
    public var gestures: GestureSettings?
    /// What holding a key does to the wheel. nil means the usual: Shift scrolls sideways.
    public var wheelKeys: WheelKeys?
    /// nil means yes.
    private var pointerMoves: Bool?
    /// Keep the pointer still while a gesture is dragged.
    public var holdsPointer: Bool { get { pointerMoves != true } set { pointerMoves = newValue ? nil : true } }
    private var snapsPointed: Bool?
    /// Snap the window under the pointer instead of the one in front.
    public var snapsUnderPointer: Bool { get { snapsPointed == true } set { snapsPointed = newValue ? true : nil } }
    /// True for a mouse whose only extra button is the wheel. Optional, so older files still load.
    public private(set) var middleOnly: Bool?
    public var hasSideButtons: Bool { middleOnly != true }

    /// A middle-only mouse has nowhere else for Back and Forward, so an unused middle button gets them.
    public mutating func setSideButtons(_ present: Bool) {
        middleOnly = !present
        guard !present, !defaultProfile.mappings.contains(where: { $0.button == 2 && $0.held.isEmpty }) else { return }
        for t in [Trigger.dragLeft, .dragRight] { if let a = DragSet.pages.actions[t] { defaultProfile.mappings.append(Mapping(button: 2, trigger: t, action: a)) } }
    }

    public init() {
        defaultProfile = Profile(name: "All apps", scroll: ScrollSettings(), mappings: [
            Mapping(button: 3, trigger: .click, action: .system(.back)),
            Mapping(button: 3, trigger: .dragLeft, action: .system(.spaceRight)),
            Mapping(button: 3, trigger: .dragRight, action: .system(.spaceLeft)),
            Mapping(button: 3, trigger: .dragUp, action: .system(.missionControl)),
            Mapping(button: 3, trigger: .dragDown, action: .system(.appExpose)),
            Mapping(button: 3, trigger: .scrollUp, action: .system(.volumeUp)),
            Mapping(button: 3, trigger: .scrollDown, action: .system(.volumeDown)),
            Mapping(button: 4, trigger: .click, action: .system(.forward)),
            Mapping(button: 4, trigger: .dragLeft, action: .snap(.leftHalf)),
            Mapping(button: 4, trigger: .dragRight, action: .snap(.rightHalf)),
            Mapping(button: 4, trigger: .dragUp, action: .snap(.maximize)),
            Mapping(button: 4, trigger: .dragDown, action: .snap(.center)),
        ])
    }

    /// App mappings override default ones with the same button and trigger; everything else is inherited.
    public func resolved(for bundleID: String?) -> ResolvedProfile {
        var result = ResolvedProfile()
        result.scroll = defaultProfile.scroll ?? ScrollSettings()
        let app = bundleID.flatMap { id in appProfiles.first { $0.bundleID == id } }
        if app?.isOff == true { return .off }
        if let scroll = app?.scroll { result.scroll = scroll }
        for m in defaultProfile.mappings + (app?.mappings ?? []) where m.button >= 2 {
            if m.held.isEmpty { result.buttons[m.button, default: [:]][m.trigger] = m.action }
            else { result.layers[m.held, default: [:]][m.button, default: [:]][m.trigger] = m.action }
        }
        let feel = gestures ?? GestureSettings()
        result.timing.drag = feel.dragDistance; result.timing.hold = feel.holdTime; result.timing.doubleClick = feel.doubleClickTime
        let mine = app ?? defaultProfile
        result.leavesAlone = Set(mine.mappings.map(\.button).filter(mine.usesNormally))
        for button in result.leavesAlone {
            result.buttons[button] = nil
            for held in Array(result.layers.keys) { result.layers[held]?[button] = nil }
        }
        if let wheel = result.buttons[2] {
            result.tilts = wheel.filter { Trigger.tilts.contains($0.key) }
            let rest = wheel.filter { !Trigger.tilts.contains($0.key) }
            result.buttons[2] = rest.isEmpty ? nil : rest
        }
        return result
    }
}

/// Loads and saves the config as a file only the current user can read.
public struct ConfigStore {
    public let url: URL
    public init(url: URL) { self.url = url }

    /// An unreadable file is moved aside rather than overwritten.
    public func load() -> AppConfig {
        guard let data = try? Data(contentsOf: url) else { return AppConfig() }
        if let config = try? JSONDecoder().decode(AppConfig.self, from: data) { return config }
        let backup = url.deletingPathExtension().appendingPathExtension("damaged-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: url, to: backup)
        return AppConfig()
    }

    public func save(_ config: AppConfig) throws {
        try PrivateFile.write(JSONEncoder.pretty.encode(config), to: url)
    }
}

public enum PrivateFile {
    public static func write(_ data: Data, to url: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

extension JSONEncoder {
    static var pretty: JSONEncoder {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e
    }
}
