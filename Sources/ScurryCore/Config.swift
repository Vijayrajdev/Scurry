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
    case copy, paste, undo, newTab, closeTab, reopenTab, screenshot, lockScreen
    case playPause, nextTrack, previousTrack, volumeUp, volumeDown, mute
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
    case key(KeyCombo)
    case system(SystemAction)
    case snap(SnapPosition)
    case openApp(path: String)
    case shortcut(name: String)
    case macro([MacroStep])
}

public enum Trigger: String, Codable, CaseIterable, Sendable {
    case click, doubleClick, hold, dragLeft, dragRight, dragUp, dragDown
    public static let drags: Set<Trigger> = [.dragLeft, .dragRight, .dragUp, .dragDown]
}

public struct Mapping: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    /// CGEvent button number: 2 = middle, 3 and up = side buttons. 0/1 (left/right) are never remapped.
    public var button: Int
    public var trigger: Trigger
    public var action: Action
    public init(button: Int, trigger: Trigger, action: Action) {
        self.button = button; self.trigger = trigger; self.action = action
    }
}

public struct ScrollSettings: Codable, Hashable, Sendable {
    public var smooth = true
    public var reverse = false
    /// 0.25...4
    public var speed = 1.0
    /// 0 (snappy) ... 1 (floaty)
    public var smoothness = 0.4
    public init() {}
}

public struct Profile: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    /// nil for the default profile.
    public var bundleID: String?
    /// nil means "same as default".
    public var scroll: ScrollSettings?
    public var mappings: [Mapping]
    public init(name: String, bundleID: String? = nil, scroll: ScrollSettings? = nil, mappings: [Mapping] = []) {
        self.name = name; self.bundleID = bundleID; self.scroll = scroll; self.mappings = mappings
    }
}

/// The settings in effect for one app, flattened for fast lookup on the input thread.
public struct ResolvedProfile: Equatable, Sendable {
    public var scroll = ScrollSettings()
    public var buttons: [Int: [Trigger: Action]] = [:]
    public init() {}
}

public struct AppConfig: Codable, Equatable, Sendable {
    public var version = 1
    public var defaultProfile: Profile
    public var appProfiles: [Profile] = []

    public init() {
        defaultProfile = Profile(name: "All apps", scroll: ScrollSettings(), mappings: [
            Mapping(button: 3, trigger: .click, action: .system(.back)),
            Mapping(button: 3, trigger: .dragLeft, action: .system(.spaceRight)),
            Mapping(button: 3, trigger: .dragRight, action: .system(.spaceLeft)),
            Mapping(button: 3, trigger: .dragUp, action: .system(.missionControl)),
            Mapping(button: 3, trigger: .dragDown, action: .system(.appExpose)),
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
        if let scroll = app?.scroll { result.scroll = scroll }
        for m in defaultProfile.mappings + (app?.mappings ?? []) where m.button >= 2 {
            result.buttons[m.button, default: [:]][m.trigger] = m.action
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
