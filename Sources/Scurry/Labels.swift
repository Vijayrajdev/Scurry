import AppKit
import ScurryCore
import SwiftUI

func buttonName(_ n: Int) -> String { n == 2 ? "Middle button" : "Button \(n + 1)" }

func appName(_ path: String) -> String {
    FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
}

extension Trigger {
    var title: String {
        switch self {
        case .click: "Click"
        case .doubleClick: "Double-click"
        case .hold: "Hold"
        case .dragLeft: "Hold + drag left"
        case .dragRight: "Hold + drag right"
        case .dragUp: "Hold + drag up"
        case .dragDown: "Hold + drag down"
        }
    }
    var symbol: String {
        switch self {
        case .click: "cursorarrow.click"
        case .doubleClick: "cursorarrow.click.2"
        case .hold: "hand.tap"
        case .dragLeft: "arrow.left"
        case .dragRight: "arrow.right"
        case .dragUp: "arrow.up"
        case .dragDown: "arrow.down"
        }
    }
}

extension SystemAction {
    static let groups: [(String, [SystemAction])] = [
        ("Navigation", [.back, .forward, .missionControl, .appExpose, .spaceLeft, .spaceRight, .showDesktop, .spotlight]),
        ("Editing and tabs", [.copy, .paste, .undo, .newTab, .closeTab, .reopenTab, .screenshot, .screenshotToolbar, .lockScreen]),
        ("Media", [.playPause, .nextTrack, .previousTrack, .volumeUp, .volumeDown, .mute]),
    ]
    var title: String {
        switch self {
        case .back: "Back"
        case .forward: "Forward"
        case .missionControl: "Mission Control"
        case .appExpose: "App Exposé"
        case .spaceLeft: "Space to the left"
        case .spaceRight: "Space to the right"
        case .showDesktop: "Show desktop"
        case .spotlight: "Spotlight"
        case .copy: "Copy"
        case .paste: "Paste"
        case .undo: "Undo"
        case .newTab: "New tab"
        case .closeTab: "Close tab"
        case .reopenTab: "Reopen closed tab"
        case .screenshot: "Screenshot of an area"
        case .screenshotToolbar: "Screenshot toolbar"
        case .lockScreen: "Lock screen"
        case .playPause: "Play or pause"
        case .nextTrack: "Next track"
        case .previousTrack: "Previous track"
        case .volumeUp: "Volume up"
        case .volumeDown: "Volume down"
        case .mute: "Mute"
        }
    }
}

extension SnapPosition {
    var title: String {
        switch self {
        case .leftHalf: "Left half"
        case .rightHalf: "Right half"
        case .topHalf: "Top half"
        case .bottomHalf: "Bottom half"
        case .topLeft: "Top left quarter"
        case .topRight: "Top right quarter"
        case .bottomLeft: "Bottom left quarter"
        case .bottomRight: "Bottom right quarter"
        case .leftThird: "Left third"
        case .centerThird: "Centre third"
        case .rightThird: "Right third"
        case .maximize: "Fill screen"
        case .center: "Centre"
        case .nextDisplay: "Next display"
        }
    }
}

extension Action {
    var title: String {
        switch self {
        case .disabled: "Do nothing"
        case .passThrough: "Use the button normally"
        case .key(let k): k.label
        case .system(let s): s.title
        case .snap(let p): "Window: \(p.title)"
        case .openApp(let path): "Open \(appName(path))"
        case .shortcut(let name): "Shortcut: \(name)"
        case .macro(let steps): "Macro, \(steps.count) step\(steps.count == 1 ? "" : "s")"
        }
    }
}

extension Action {
    var symbol: String {
        switch self {
        case .disabled: "nosign"
        case .passThrough: "computermouse"
        case .key: "keyboard"
        case .snap(let p): p.symbol
        case .openApp: "app.badge"
        case .shortcut: "square.2.layers.3d"
        case .macro: "list.number"
        case .system(let a):
            switch a {
            case .back: "chevron.backward"
            case .forward: "chevron.forward"
            case .missionControl: "rectangle.3.group"
            case .appExpose: "macwindow.on.rectangle"
            case .spaceLeft: "arrow.left.square"
            case .spaceRight: "arrow.right.square"
            case .showDesktop: "menubar.dock.rectangle"
            case .spotlight: "magnifyingglass"
            case .copy: "doc.on.doc"
            case .paste: "doc.on.clipboard"
            case .undo: "arrow.uturn.backward"
            case .newTab: "plus.square"
            case .closeTab: "xmark.square"
            case .reopenTab: "arrow.counterclockwise"
            case .screenshot: "camera.viewfinder"
            case .screenshotToolbar: "menubar.rectangle"
            case .lockScreen: "lock"
            case .playPause: "playpause"
            case .nextTrack: "forward"
            case .previousTrack: "backward"
            case .volumeUp: "speaker.wave.3"
            case .volumeDown: "speaker.wave.1"
            case .mute: "speaker.slash"
            }
        }
    }
}

extension SnapPosition {
    var symbol: String {
        switch self {
        case .leftHalf, .leftThird: "rectangle.lefthalf.filled"
        case .rightHalf, .rightThird: "rectangle.righthalf.filled"
        case .topHalf: "rectangle.tophalf.filled"
        case .bottomHalf: "rectangle.bottomhalf.filled"
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        case .centerThird, .center: "rectangle.center.inset.filled"
        case .maximize: "rectangle.fill"
        case .nextDisplay: "display.2"
        }
    }
}

extension AppModel.Status {
    var shortTitle: String {
        switch self {
        case .active: "On"
        case .paused: "Paused"
        default: "Needs attention"
        }
    }
    var title: String {
        switch self {
        case .active: "Scurry is on"
        case .paused: "Paused"
        case .needsPermission: "Accessibility permission needed"
        case .failed: "Could not connect to the mouse"
        }
    }
    var symbol: String {
        switch self {
        case .active: "checkmark.circle.fill"
        case .paused: "pause.circle.fill"
        case .needsPermission: "hand.raised.fill"
        case .failed: "exclamationmark.triangle.fill"
        }
    }
}
