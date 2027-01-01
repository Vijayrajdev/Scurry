/// How to go back and forward in each app. To add an app, add its bundle identifier to `styles`.
/// Find it in Terminal with: osascript -e 'id of app "Name"'
public enum Navigation: Hashable, Sendable {
    /// Send the mouse's own side buttons, for apps that understand them.
    case mouseButtons
    case keys(back: Shortcut, forward: Shortcut)
    /// The app has no Back or Forward, and the usual shortcut would change what you're writing.
    case none

    public static func style(for bundleID: String?) -> Navigation { bundleID.flatMap { styles[$0] } ?? brackets }

    /// ⌘[ and ⌘], which Safari, Finder and most Mac apps use.
    static let brackets = Navigation.keys(back: Shortcut(.character("["), KeyModifier.command), forward: Shortcut(.character("]"), KeyModifier.command))
    /// ⌃- and ⌃⇧-. In these editors ⌘[ changes a line's indentation.
    static let editor = Navigation.keys(back: Shortcut(.character("-"), KeyModifier.control), forward: Shortcut(.character("-"), KeyModifier.control, KeyModifier.shift))
    /// ⌃⌘← and ⌃⌘→.
    static let xcode = Navigation.keys(back: Shortcut(.position(123), KeyModifier.control, KeyModifier.command), forward: Shortcut(.position(124), KeyModifier.control, KeyModifier.command))

    static let styles: [String: Navigation] = [
        "com.google.Chrome": .mouseButtons,
        "org.mozilla.firefox": .mouseButtons,

        "com.microsoft.VSCode": editor,
        "com.microsoft.VSCodeInsiders": editor,
        "com.vscodium": editor,
        "com.todesktop.230313mzl4w4u92": editor, // Cursor
        "com.exafunction.windsurf": editor,
        "dev.zed.Zed": editor,
        "com.sublimetext.4": editor,

        "com.apple.dt.Xcode": xcode,

        // ⌘[ and ⌘] change the indentation here.
        "com.apple.mail": Navigation.none,
        "com.apple.Notes": Navigation.none,
        "com.apple.reminders": Navigation.none,
        // And here they change the size of the text.
        "com.microsoft.Word": Navigation.none,
    ]
}
