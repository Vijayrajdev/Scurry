import AppKit
import ScurryCore

/// Says why an action did nothing when its macOS shortcut is turned off.
@MainActor enum ShortcutAlert {
    private static var shown: Set<SystemAction> = []

    /// Once per action each time Scurry runs, so pressing the button again doesn't keep interrupting.
    static func show(_ action: SystemAction) {
        guard shown.insert(action).inserted else { return }
        let alert = NSAlert()
        alert.messageText = "\(action.title) is turned off in macOS"
        alert.informativeText = "Scurry uses the macOS keyboard shortcut for this, and it's off or can't be used. Turn it on in Keyboard settings, under Keyboard Shortcuts, or choose another action for the button."
            + (action == .spotlight ? " If you use another launcher, choose Open an app or Keyboard shortcut instead." : "")
        alert.addButton(withTitle: "Open Keyboard Settings")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn, let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Shortcuts") { NSWorkspace.shared.open(url) }
    }
}
