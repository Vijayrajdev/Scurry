import AppKit
import ScurryCore
import SwiftUI

func buttonName(_ n: Int) -> String { n == 2 ? L("Middle button") : n == LogitechSettings.button ? L("Gesture button") : L("Button \(n + 1)") }

func appName(_ path: String) -> String {
    FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
}

extension Trigger {
    var title: String {
        switch self {
        case .click: L("Click")
        case .doubleClick: L("Double-click")
        case .hold: L("Hold")
        case .dragLeft: L("Hold + drag left")
        case .dragRight: L("Hold + drag right")
        case .dragUp: L("Hold + drag up")
        case .dragDown: L("Hold + drag down")
        case .scrollUp: L("Hold + scroll up")
        case .scrollDown: L("Hold + scroll down")
        case .withMiddle: L("Hold + press the wheel")
        case .withButton4: L("Hold + press Button 4")
        case .withButton5: L("Hold + press Button 5")
        case .tiltLeft: L("Tilt the wheel left")
        case .tiltRight: L("Tilt the wheel right")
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
        (L("Navigation"), [.back, .forward, .missionControl, .appExpose, .spaceLeft, .spaceRight, .showDesktop, .spotlight, .appLauncher, .previousApp]),
        (L("Editing"), [.copy, .paste, .cut, .undo, .redo, .selectAll, .emoji, .lookUp, .snippets]),
        (L("Tabs and zoom"), [.nextTab, .previousTab, .newTab, .closeTab, .reopenTab, .reload, .zoomIn, .zoomOut, .zoomReset, .smartZoom]),
        (L("Apps and screen"), [.closeWindow, .minimize, .hideApp, .quitApp, .screenshot, .screenshotToolbar, .sleepDisplay, .lockScreen]),
        (L("Displays"), [.brightnessUp, .brightnessDown, .contrastUp, .contrastDown, .nextPreset, .nextInput, .blackout, .faceLight, .displayOff, .displaysOn, .extraBright]),
        (L("Mouse clicks"), [.middleClick, .button4Click, .button5Click]),
        (L("Media"), [.playPause, .nextTrack, .previousTrack, .volumeUp, .volumeDown, .mute]),
    ]
    var title: String {
        switch self {
        case .back: L("Back")
        case .forward: L("Forward")
        case .missionControl: L("Mission Control")
        case .appExpose: L("App Exposé")
        case .spaceLeft: L("Space to the left")
        case .spaceRight: L("Space to the right")
        case .showDesktop: L("Show desktop")
        case .spotlight: L("Spotlight")
        case .copy: L("Copy")
        case .paste: L("Paste")
        case .undo: L("Undo")
        case .newTab: L("New tab")
        case .closeTab: L("Close tab")
        case .reopenTab: L("Reopen closed tab")
        case .screenshot: L("Screenshot of an area")
        case .screenshotToolbar: L("Screenshot toolbar")
        case .lockScreen: L("Lock screen")
        case .playPause: L("Play or pause")
        case .nextTrack: L("Next track")
        case .previousTrack: L("Previous track")
        case .volumeUp: L("Volume up")
        case .volumeDown: L("Volume down")
        case .mute: L("Mute")
        case .zoomIn: L("Zoom in")
        case .zoomOut: L("Zoom out")
        case .zoomReset: L("Actual size")
        case .cut: L("Cut")
        case .redo: L("Redo")
        case .selectAll: L("Select all")
        case .emoji: L("Emoji and symbols")
        case .lookUp: L("Look up the word")
        case .nextTab: L("Next tab")
        case .previousTab: L("Previous tab")
        case .reload: L("Reload")
        case .closeWindow: L("Close window")
        case .minimize: L("Minimise window")
        case .hideApp: L("Hide app")
        case .quitApp: L("Quit app")
        case .previousApp: L("Previous app")
        case .appLauncher: if #available(macOS 26, *) { L("Apps") } else { L("Launchpad") }
        case .middleClick: L("Middle click")
        case .button4Click: L("Button 4 click")
        case .button5Click: L("Button 5 click")
        case .brightnessUp: L("Brightness up")
        case .brightnessDown: L("Brightness down")
        case .sleepDisplay: L("Turn the display off")
        case .contrastUp: L("Contrast up")
        case .contrastDown: L("Contrast down")
        case .nextInput: L("Next input")
        case .nextPreset: L("Next display preset")
        case .blackout: L("Black out the display")
        case .faceLight: L("Face light")
        case .displayOff: L("Disconnect the display")
        case .displaysOn: L("Reconnect every display")
        case .extraBright: L("Extra brightness")
        case .smartZoom: L("Smart zoom")
        case .snippets: L("Show my snippets")
        }
    }
}

extension SnapPosition {
    static let groups: [(String, [SnapPosition])] = [
        (L("Halves"), [.leftHalf, .rightHalf, .topHalf, .bottomHalf]),
        (L("Quarters"), [.topLeft, .topRight, .bottomLeft, .bottomRight]),
        (L("Thirds"), [.leftThird, .centerThird, .rightThird, .leftTwoThirds, .rightTwoThirds]),
        (L("Sixths"), [.topLeftSixth, .topCenterSixth, .topRightSixth, .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth]),
    ]
    static let others: [SnapPosition] = [.maximize, .center, .previousDisplay, .nextDisplay, .restore]
    var title: String {
        switch self {
        case .leftHalf: L("Left half")
        case .rightHalf: L("Right half")
        case .topHalf: L("Top half")
        case .bottomHalf: L("Bottom half")
        case .topLeft: L("Top left quarter")
        case .topRight: L("Top right quarter")
        case .bottomLeft: L("Bottom left quarter")
        case .bottomRight: L("Bottom right quarter")
        case .leftThird: L("Left third")
        case .centerThird: L("Centre third")
        case .rightThird: L("Right third")
        case .maximize: L("Fill screen")
        case .center: L("Centre")
        case .nextDisplay: L("Next display")
        case .previousDisplay: L("Previous display")
        case .restore: L("Restore previous size")
        case .leftTwoThirds: L("Left two thirds")
        case .rightTwoThirds: L("Right two thirds")
        case .topLeftSixth: L("Top left sixth")
        case .topCenterSixth: L("Top centre sixth")
        case .topRightSixth: L("Top right sixth")
        case .bottomLeftSixth: L("Bottom left sixth")
        case .bottomCenterSixth: L("Bottom centre sixth")
        case .bottomRightSixth: L("Bottom right sixth")
        }
    }
}

extension Action {
    var title: String {
        switch self {
        case .disabled: L("Do nothing")
        case .passThrough: L("Use the button normally")
        case .key(let k): k.label
        case .system(let s): s.title
        case .snap(let p): L("Window: \(p.title)")
        case .openApp(let path, let id): L("Open \(appName(Opener.app(path, id)?.path ?? path))")
        case .openFile(let path): L("Open \(FileManager.default.displayName(atPath: path))")
        case .openWebsite(let address): L("Open \(Website.url(address)?.host() ?? address)")
        case .typeText(let text): L("Type “\(text.count > 24 ? text.prefix(24) + "…" : text[...])”")
        case .shortcut(let name): L("Shortcut: \(name)")
        case .macro(let steps): steps.count == 1 ? L("Macro, 1 step") : L("Macro, \(steps.count) steps")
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
            case .displayOff: "display.trianglebadge.exclamationmark"
            case .displaysOn: "display.2"
            case .extraBright: "sun.max.trianglebadge.exclamationmark"
            case .smartZoom: "arrow.up.left.and.down.right.magnifyingglass"
            case .snippets: "text.badge.plus"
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
        case .active: L("On")
        case .paused: L("Paused")
        default: L("Needs attention")
        }
    }
    var title: String {
        switch self {
        case .active: L("Scurry is on")
        case .paused: L("Paused")
        case .needsPermission: L("Accessibility permission needed")
        case .failed: L("Could not connect to the mouse")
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
