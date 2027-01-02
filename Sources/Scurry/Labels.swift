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
        case .scrollUp: "Hold + scroll up"
        case .scrollDown: "Hold + scroll down"
        case .withMiddle: "Hold + press the wheel"
        case .withButton4: "Hold + press Button 4"
        case .withButton5: "Hold + press Button 5"
        case .tiltLeft: "Tilt the wheel left"
        case .tiltRight: "Tilt the wheel right"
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
        case .scrollUp: "arrow.up.circle"
        case .scrollDown: "arrow.down.circle"
        case .withMiddle, .withButton4, .withButton5: "plus.circle"
        case .tiltLeft: "arrow.left.to.line"
        case .tiltRight: "arrow.right.to.line"
        }
    }
}

extension SystemAction {
    static let groups: [(String, [SystemAction])] = [
        ("Navigation", [.back, .forward, .missionControl, .appExpose, .spaceLeft, .spaceRight, .showDesktop, .spotlight, .appLauncher, .previousApp]),
        ("Editing", [.copy, .paste, .cut, .undo, .redo, .selectAll, .emoji, .lookUp]),
        ("Tabs and zoom", [.nextTab, .previousTab, .newTab, .closeTab, .reopenTab, .reload, .zoomIn, .zoomOut, .zoomReset]),
        ("Apps and screen", [.closeWindow, .minimize, .hideApp, .quitApp, .screenshot, .screenshotToolbar, .sleepDisplay, .lockScreen]),
        ("Displays", [.brightnessUp, .brightnessDown, .contrastUp, .contrastDown, .nextPreset, .nextInput, .blackout, .faceLight]),
        ("Mouse clicks", [.middleClick, .button4Click, .button5Click]),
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
        case .zoomIn: "Zoom in"
        case .zoomOut: "Zoom out"
        case .zoomReset: "Actual size"
        case .cut: "Cut"
        case .redo: "Redo"
        case .selectAll: "Select all"
        case .emoji: "Emoji and symbols"
        case .lookUp: "Look up the word"
        case .nextTab: "Next tab"
        case .previousTab: "Previous tab"
        case .reload: "Reload"
        case .closeWindow: "Close window"
        case .minimize: "Minimise window"
        case .hideApp: "Hide app"
        case .quitApp: "Quit app"
        case .previousApp: "Previous app"
        case .appLauncher: if #available(macOS 26, *) { "Apps" } else { "Launchpad" }
        case .middleClick: "Middle click"
        case .button4Click: "Button 4 click"
        case .button5Click: "Button 5 click"
        case .brightnessUp: "Brightness up"
        case .brightnessDown: "Brightness down"
        case .sleepDisplay: "Turn the display off"
        case .contrastUp: "Contrast up"
        case .contrastDown: "Contrast down"
        case .nextInput: "Next input"
        case .nextPreset: "Next display preset"
        case .blackout: "Black out the display"
        case .faceLight: "Face light"
        }
    }
}

extension SnapPosition {
    static let groups: [(String, [SnapPosition])] = [
        ("Halves", [.leftHalf, .rightHalf, .topHalf, .bottomHalf]),
        ("Quarters", [.topLeft, .topRight, .bottomLeft, .bottomRight]),
        ("Thirds", [.leftThird, .centerThird, .rightThird, .leftTwoThirds, .rightTwoThirds]),
        ("Sixths", [.topLeftSixth, .topCenterSixth, .topRightSixth, .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth]),
    ]
    static let others: [SnapPosition] = [.maximize, .center, .previousDisplay, .nextDisplay, .restore]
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
        case .previousDisplay: "Previous display"
        case .restore: "Restore previous size"
        case .leftTwoThirds: "Left two thirds"
        case .rightTwoThirds: "Right two thirds"
        case .topLeftSixth: "Top left sixth"
        case .topCenterSixth: "Top centre sixth"
        case .topRightSixth: "Top right sixth"
        case .bottomLeftSixth: "Bottom left sixth"
        case .bottomCenterSixth: "Bottom centre sixth"
        case .bottomRightSixth: "Bottom right sixth"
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
        case .openApp(let path, let id): "Open \(appName(Opener.app(path, id)?.path ?? path))"
        case .openFile(let path): "Open \(FileManager.default.displayName(atPath: path))"
        case .openWebsite(let address): "Open \(Website.url(address)?.host() ?? address)"
        case .typeText(let text): "Type “\(text.count > 24 ? text.prefix(24) + "…" : text[...])”"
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
        case .openFile: "folder"
        case .openWebsite: "globe"
        case .typeText: "character.cursor.ibeam"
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
            case .zoomIn: "plus.magnifyingglass"
            case .zoomOut: "minus.magnifyingglass"
            case .zoomReset: "1.magnifyingglass"
            case .cut: "scissors"
            case .redo: "arrow.uturn.forward"
            case .selectAll: "checklist.checked"
            case .emoji: "face.smiling"
            case .lookUp: "character.book.closed"
            case .nextTab: "arrow.right.to.line"
            case .previousTab: "arrow.left.to.line"
            case .reload: "arrow.clockwise"
            case .closeWindow: "xmark.rectangle"
            case .minimize: "minus.rectangle"
            case .hideApp: "eye.slash"
            case .quitApp: "power"
            case .previousApp: "arrow.left.arrow.right.square"
            case .appLauncher: "square.grid.3x3"
            case .middleClick, .button4Click, .button5Click: "computermouse"
            case .brightnessUp: "sun.max"
            case .brightnessDown: "sun.min"
            case .sleepDisplay: "moon.zzz"
            case .contrastUp: "circle.righthalf.filled"
            case .contrastDown: "circle.lefthalf.filled"
            case .nextInput: "cable.connector"
            case .nextPreset: "slider.horizontal.3"
            case .blackout: "rectangle.fill"
            case .faceLight: "light.panel"
            }
        }
    }
}

extension SnapPosition {
    var symbol: String {
        switch self {
        case .leftHalf, .leftThird, .leftTwoThirds: "rectangle.lefthalf.filled"
        case .rightHalf, .rightThird, .rightTwoThirds: "rectangle.righthalf.filled"
        case .topHalf, .topCenterSixth: "rectangle.tophalf.filled"
        case .bottomHalf, .bottomCenterSixth: "rectangle.bottomhalf.filled"
        case .topLeft, .topLeftSixth: "rectangle.inset.topleft.filled"
        case .topRight, .topRightSixth: "rectangle.inset.topright.filled"
        case .bottomLeft, .bottomLeftSixth: "rectangle.inset.bottomleft.filled"
        case .bottomRight, .bottomRightSixth: "rectangle.inset.bottomright.filled"
        case .centerThird, .center: "rectangle.center.inset.filled"
        case .maximize: "rectangle.fill"
        case .nextDisplay, .previousDisplay: "display.2"
        case .restore: "arrow.uturn.backward.square"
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
