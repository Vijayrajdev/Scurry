import AppKit
import ScurryCore
import os

/// Says what went wrong, once at a time, so a button pressed again doesn't pile up messages.
@MainActor enum Problem {
    private static var isShowing = false
    nonisolated static func show(_ title: String, _ detail: String) {
        DispatchQueue.main.async {
            guard !isShowing else { return }
            isShowing = true
            defer { isShowing = false }
            let alert = NSAlert()
            alert.messageText = title; alert.informativeText = detail
            NSApp.activate()
            alert.runModal()
        }
    }
}

/// Opens apps, files and websites, and says so if it can't.
enum Opener {
    /// Where an app is now. Its identifier finds it again after it has moved or been renamed.
    static func app(_ path: String, _ id: String?) -> URL? {
        if FileManager.default.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
        return id.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    }

    static func openApp(_ path: String, _ id: String?) {
        guard let url = app(path, id) else {
            Problem.show(L("\(appName(path)) can't be found"), L("It may have been deleted. Choose the app again on Scurry's Buttons page.")); return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, error in
            if let error { Problem.show(L("\(appName(url.path)) couldn't be opened"), error.localizedDescription) }
        }
    }
    static func openFile(_ path: String) {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else {
            Problem.show(L("\(url.lastPathComponent) can't be found"), L("It may have been moved, renamed or deleted. Choose it again on Scurry's Buttons page.")); return
        }
        NSWorkspace.shared.open(url, configuration: .init()) { _, error in
            if let error { Problem.show(L("\(url.lastPathComponent) couldn't be opened"), error.localizedDescription) }
        }
    }
    static func openWebsite(_ text: String) {
        guard let url = Website.url(text) else { Problem.show(L("That address can't be opened"), L("“\(text.prefix(200))” isn't a website address.")); return }
        NSWorkspace.shared.open(url, configuration: .init()) { _, error in
            if let error { Problem.show(L("The website couldn't be opened"), error.localizedDescription) }
        }
    }
}

/// Apple Shortcuts, through the command that comes with macOS.
enum Shortcuts {
    private static let known = OSAllocatedUnfairLock(initialState: (names: Set<String>(), read: Date.distantPast))

    /// nil if the list can't be read. Call off the main thread.
    static func list() -> [String]? {
        guard let r = output(["list"], limit: 15), r.status == 0 else { return nil }
        let names = r.text.split(separator: "\n").map(String.init)
        known.withLock { $0 = (Set(names), Date()) }
        return names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func run(_ name: String) {
        // A name that looks like an option would be read as one.
        guard !name.isEmpty, !name.hasPrefix("-") else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            // The command waits for ever if there's no such Shortcut, so look first.
            let (has, age) = known.withLock { ($0.names.contains(name), -$0.read.timeIntervalSinceNow) }
            if !has || age > 600, let names = list(), !names.contains(name) {
                Problem.show(L("There's no Shortcut called “\(name)”"), L("It may have been renamed or deleted. Choose it again on Scurry's Buttons page.")); return
            }
            guard let r = output(["run", name], limit: nil) else { Problem.show(L("The Shortcut couldn't be started"), L("“\(name)” didn't run.")); return }
            if r.status != 0, !r.text.localizedCaseInsensitiveContains("cancel") {
                Problem.show(L("The Shortcut “\(name)” stopped"), r.text.isEmpty ? L("Open it in the Shortcuts app to see why.") : String(r.text.prefix(400)))
            }
        }
    }

    /// Arguments go straight to the program; no shell is involved.
    private static func output(_ arguments: [String], limit: Double?) -> (status: Int32, text: String)? {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = arguments
        p.standardInput = FileHandle.nullDevice
        // What a Shortcut returns could be anything, so only its errors are kept.
        p.standardOutput = arguments[0] == "list" ? pipe : FileHandle.nullDevice
        p.standardError = arguments[0] == "list" ? FileHandle.nullDevice : pipe
        guard (try? p.run()) != nil else { return nil }
        let stop = DispatchWorkItem { if p.isRunning { p.terminate() } }
        if let limit { DispatchQueue.global().asyncAfter(deadline: .now() + limit, execute: stop) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit(); stop.cancel()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
