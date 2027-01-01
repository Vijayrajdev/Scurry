import Foundation

/// Everything Scurry keeps on a Mac besides the app itself.
public struct SavedData {
    public let folder: URL
    public let domain: String
    let preferences: URL
    public init(folder: URL, domain: String, preferences: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences")) {
        self.folder = folder; self.domain = domain; self.preferences = preferences
    }

    /// Settings, and any damaged settings files that were set aside.
    public func removeFolder() throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    /// Do this last: macOS adds to an app's preferences while its windows are open.
    public func removePreferences() {
        CFPreferencesAppSynchronize(domain as CFString)
        // Deleting the file is enough. Clearing the values first makes macOS write an empty file again seconds later.
        try? FileManager.default.removeItem(at: preferences.appendingPathComponent(domain + ".plist"))
    }
}
