import ScurryCore
import AppKit

MainActor.assumeIsolated {
    let words = CommandLine.arguments
    if words.count > 2, words[1] == DisplaySwitch.helperWord { DisplaySwitch.wait(words.dropFirst(2).compactMap { UInt32($0) }); exit(0) }
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
