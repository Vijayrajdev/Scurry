import AppKit
import Combine
import ScurryCore
import ServiceManagement
import SwiftUI
import os

@MainActor final class AppModel: ObservableObject {
    enum Status { case active, paused, needsPermission, failed }

    @Published var config: AppConfig { didSet { if config != oldValue { configChanged() } } }
    @Published private(set) var hasPermission = AXIsProcessTrusted()
    @Published private(set) var isRunning = false
    @Published var isPaused = false { didSet { if isPaused { runner.cancelAll() }; refresh() } }
    @Published private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @Published var message: String?
    @Published var isFullScreen = false
    @Published var showsMenuBarIcon = !UserDefaults.standard.bool(forKey: "hidesMenuBarIcon") {
        didSet { UserDefaults.standard.set(!showsMenuBarIcon, forKey: "hidesMenuBarIcon") }
    }

    /// True until someone finishes or skips the first-run guide.
    @Published var showsGuide: Bool { didSet { UserDefaults.standard.set(!showsGuide, forKey: "finishedGuide") } }

    /// The 3D entrance plays once per window, not on every page change.
    var playedEntrance = false
    /// Set to open the window on a particular page.
    @Published var requestedPage: Page?
    let engine = InputEngine()
    private let runner: ActionRunner
    private let pointer = PointerSpeed()
    private let store: ConfigStore
    private let data: SavedData
    /// Set once Scurry's data has been removed, so quitting doesn't write it again.
    private(set) var isRemoved = false
    /// While set, actions are reported here instead of being carried out.
    private let practice = OSAllocatedUnfairLock<(@Sendable (Action, Int, Trigger) -> Void)?>(initialState: nil)
    private var saveTask: Task<Void, Never>?
    private var frontmost: String?
    private var observers: [NSObjectProtocol] = []

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Scurry")
        data = SavedData(folder: dir, domain: Bundle.main.bundleIdentifier ?? "com.vijayrajdev.scurry")
        store = ConfigStore(url: dir.appendingPathComponent("config.json"))
        // Anyone who already has settings doesn't need the guide.
        let finished = UserDefaults.standard.object(forKey: "finishedGuide") as? Bool ?? FileManager.default.fileExists(atPath: store.url.path)
        UserDefaults.standard.set(finished, forKey: "finishedGuide")
        showsGuide = !finished
        runner = ActionRunner { [engine] in engine.click($0, flags: $1) }
        config = store.load()
        engine.onAction = { [runner, practice] action, button, trigger in
            if let report = practice.withLock({ $0 }) { report(action, button, trigger) } else { runner.run(action, button: button, trigger: trigger) }
        }
        engine.onZoom = { [runner] in runner.run($0 ? .zoomIn : .zoomOut) }
        engine.attachDisplayLink()
        frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        pushProfile()

        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.frontmost = id; self?.pushProfile() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [engine] _ in engine.refreshWindows() })
        // The button could come up while nobody is looking, so never leave the pointer held.
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [engine] _ in engine.releasePointer() })
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.engine.attachDisplayLink() }
        })
        // Notices a granted or revoked permission. A tap left behind
        // after permission is revoked can block input, so this check matters for safety.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        refresh()
    }

    var status: Status {
        if !hasPermission { return .needsPermission }
        if isPaused { return .paused }
        return isRunning ? .active : .failed
    }

    private func refresh() {
        let trusted = AXIsProcessTrusted()
        if trusted != hasPermission { hasPermission = trusted }
        pointer.apply(!isPaused ? config.pointerSpeed : nil)
        let shouldRun = trusted && !isPaused
        guard shouldRun != isRunning else { engine.refreshWindows(); return }
        engine.setRunning(shouldRun) { [weak self] running in
            Task { @MainActor in if self?.isRunning != running { self?.isRunning = running } }
        }
    }

    private func pushProfile() {
        // macOS's own natural scrolling turns the wheel's numbers around.
        engine.setSettings(config.inputSettings(front: frontmost, flipped: UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true))
        runner.setSnapsUnderPointer(config.snapsUnderPointer)
    }

    /// Leaves the Mac as it was found.
    func handBack() { engine.shutDown(); pointer.apply(nil) }

    private func configChanged() {
        pushProfile()
        refresh()
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { saveNow() }
        }
    }

    /// For the guide's practice step. nil goes back to normal.
    func practise(_ report: (@MainActor (Action, Int, Trigger) -> Void)?) {
        let send: (@Sendable (Action, Int, Trigger) -> Void)? = report.map { r in { @Sendable a, b, t in Task { @MainActor in r(a, b, t) } } }
        practice.withLock { $0 = send }
    }

    func saveNow() {
        guard !isRemoved else { return }
        do { try store.save(config) } catch { message = "Your settings could not be saved: \(error.localizedDescription)" }
    }

    // MARK: System

    func requestPermission() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func setLaunchAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { message = "Launch at login could not be changed: \(error.localizedDescription)" }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Clears the login item and everything Scurry has saved, shows the app so it can go to the Trash, and quits.
    func removeData() {
        saveTask?.cancel()
        runner.cancelAll()
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            try data.removeFolder()
        } catch { message = "Scurry's data could not be removed: \(error.localizedDescription)"; return }
        isRemoved = true
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        NSApp.terminate(nil)
    }
    /// The last thing before quitting.
    func finishRemoving() { if isRemoved { data.removePreferences() } }

    // MARK: Profiles

    func profile(_ id: UUID?) -> Binding<Profile> {
        Binding(
            get: { [self] in config.appProfiles.first { $0.id == id } ?? config.defaultProfile },
            set: { [self] new in
                if let i = config.appProfiles.firstIndex(where: { $0.id == new.id }) { config.appProfiles[i] = new }
                else if new.id == config.defaultProfile.id { config.defaultProfile = new }
            })
    }
}
