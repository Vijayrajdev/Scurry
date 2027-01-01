import Foundation

/// The shortcuts macOS lets people change or turn off in System Settings, under Keyboard.
public enum SystemShortcuts {
    public enum State: Equatable, Sendable {
        case on(Shortcut)
        /// Turned off, or set to something Scurry can't press.
        case unavailable
    }

    /// The numbers macOS saves these shortcuts under.
    static func id(for action: SystemAction) -> Int? {
        switch action {
        case .missionControl: 32
        case .appExpose: 33
        case .showDesktop: 36
        case .spotlight: 64
        case .spaceLeft: 79
        case .spaceRight: 81
        case .screenshot: 30
        case .screenshotToolbar: 184
        case .lookUp: 70
        default: nil
        }
    }

    /// `saved` is `AppleSymbolicHotKeys` from the `com.apple.symbolichotkeys` settings. nil if the action isn't one of these.
    public static func state(of action: SystemAction, saved: [String: Any]) -> State? {
        guard let id = id(for: action), let usual = action.shortcut else { return nil }
        // macOS saves only what was changed, and sometimes only whether it's on.
        guard let entry = saved[String(id)] as? [String: Any] else { return .on(usual) }
        if let enabled = entry["enabled"] as? NSNumber, !enabled.boolValue { return .unavailable }
        guard let value = entry["value"] as? [String: Any] else { return .on(usual) }
        // A character, a key position and modifiers. 65535 means there isn't one.
        guard value["type"] as? String ?? "standard" == "standard",
              let numbers = (value["parameters"] as? [NSNumber])?.map(\.int64Value), numbers.count == 3, numbers[2] >= 0 else { return .unavailable }
        let modifiers = UInt64(numbers[2])
        if (0..<128).contains(numbers[1]) { return .on(Shortcut(.position(UInt16(numbers[1])), modifiers)) }
        if (33..<127).contains(numbers[0]), let c = UnicodeScalar(UInt32(numbers[0])) { return .on(Shortcut(.character(Character(c)), modifiers)) }
        return .unavailable
    }
}
