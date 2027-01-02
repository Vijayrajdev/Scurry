import Carbon.HIToolbox
import Foundation

/// A key to press: where it is on the keyboard, and the Shift or Option it needs there.
public struct KeyStroke: Hashable, Sendable {
    public var keyCode: UInt16
    /// Raw CGEventFlags.
    public var modifiers: UInt64
    public init(keyCode: UInt16, modifiers: UInt64 = 0) { self.keyCode = keyCode; self.modifiers = modifiers }
}

/// Raw CGEventFlags for the four modifier keys.
public enum KeyModifier {
    public static let shift: UInt64 = 0x20000, control: UInt64 = 0x40000, option: UInt64 = 0x80000, command: UInt64 = 0x100000
}

/// Where each character is on one keyboard layout.
public struct KeyLayout: Sendable {
    private var strokes: [Character: KeyStroke] = [:]

    /// `data` is the layout's `kTISPropertyUnicodeKeyLayoutData`.
    public init(data: Data, keyboardType: UInt32) {
        // The Command state comes first, because some layouts move their letters while Command is held (Dvorak - QWERTY ⌘)
        // and others only have Latin letters there (Russian, Greek).
        let states: [(carbon: UInt32, modifiers: UInt64)] = [
            (UInt32(cmdKey >> 8), 0), (0, 0), (UInt32(shiftKey >> 8), KeyModifier.shift), (UInt32(optionKey >> 8), KeyModifier.option),
            (UInt32((optionKey | shiftKey) >> 8), KeyModifier.option | KeyModifier.shift),
        ]
        // The number pad is left out: apps treat its keys as different ones.
        let keys = (0..<UInt16(127)).filter { !(65...92).contains($0) }
        data.withUnsafeBytes { raw in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return }
            for state in states {
                for key in keys {
                    var dead: UInt32 = 0, count = 0
                    var text = [UniChar](repeating: 0, count: 4)
                    guard UCKeyTranslate(layout, key, UInt16(kUCKeyActionDown), state.carbon, keyboardType, OptionBits(kUCKeyTranslateNoDeadKeysMask),
                                         &dead, text.count, &count, &text) == noErr, count > 0 else { continue }
                    let s = String(utf16CodeUnits: text, count: count)
                    if s.count == 1, let c = s.first, strokes[c] == nil { strokes[c] = KeyStroke(keyCode: key, modifiers: state.modifiers) }
                }
            }
        }
    }

    public func stroke(for character: Character) -> KeyStroke? { strokes[character] }
}

/// A keyboard shortcut written the way people read it, so it doesn't depend on where the keys are.
public struct Shortcut: Hashable, Sendable {
    public enum Key: Hashable, Sendable {
        /// Found on the current keyboard layout when it's needed.
        case character(Character)
        /// Keys that are in the same place on every layout.
        case position(UInt16)
    }
    public var key: Key
    public var modifiers: UInt64
    public init(_ key: Key, _ modifiers: UInt64...) { self.key = key; self.modifiers = modifiers.reduce(0, |) }
}

extension SystemAction {
    /// nil for actions that aren't done with a shortcut, and for Back and Forward, which depend on the app.
    public var shortcut: Shortcut? {
        typealias M = KeyModifier
        return switch self {
        case .missionControl: Shortcut(.position(126), M.control)
        case .appExpose: Shortcut(.position(125), M.control)
        case .spaceLeft: Shortcut(.position(123), M.control)
        case .spaceRight: Shortcut(.position(124), M.control)
        case .showDesktop: Shortcut(.position(103))
        case .spotlight: Shortcut(.position(49), M.command)
        // macOS looks for the screenshot shortcuts by position, so these are the 4 and 5 keys on every layout.
        case .screenshot: Shortcut(.position(21), M.command, M.shift)
        case .screenshotToolbar: Shortcut(.position(23), M.command, M.shift)
        case .copy: Shortcut(.character("c"), M.command)
        case .paste: Shortcut(.character("v"), M.command)
        case .undo: Shortcut(.character("z"), M.command)
        case .newTab: Shortcut(.character("t"), M.command)
        case .closeTab: Shortcut(.character("w"), M.command)
        case .reopenTab: Shortcut(.character("t"), M.command, M.shift)
        case .lockScreen: Shortcut(.character("q"), M.command, M.control)
        case .zoomIn: Shortcut(.character("+"), M.command)
        case .zoomOut: Shortcut(.character("-"), M.command)
        case .zoomReset: Shortcut(.character("0"), M.command)
        case .cut: Shortcut(.character("x"), M.command)
        case .redo: Shortcut(.character("z"), M.command, M.shift)
        case .selectAll: Shortcut(.character("a"), M.command)
        case .reload: Shortcut(.character("r"), M.command)
        case .lookUp: Shortcut(.character("d"), M.command, M.control)
        case .emoji: Shortcut(.position(49), M.command, M.control)
        case .nextTab: Shortcut(.position(48), M.control)
        case .previousTab: Shortcut(.position(48), M.control, M.shift)
        case .back, .forward, .playPause, .nextTrack, .previousTrack, .volumeUp, .volumeDown, .mute,
             .closeWindow, .minimize, .hideApp, .quitApp, .previousApp, .appLauncher,
             .middleClick, .button4Click, .button5Click, .brightnessUp, .brightnessDown, .sleepDisplay,
             .contrastUp, .contrastDown, .nextInput, .nextPreset, .blackout, .faceLight,
             .displayOff, .displaysOn, .extraBright, .smartZoom, .snippets: nil
        }
    }
}
