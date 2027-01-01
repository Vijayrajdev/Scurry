import AppKit
import Combine
import ScurryCore
import ServiceManagement
import SwiftUI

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

    /// The 3D entrance plays once per window, not on every page change.
    var playedEntrance = false
    /// Set to open the window on a particular page.
    @Published var requestedPage: Page?
    let engine = InputEngine()
    private let runner: ActionRunner
    private let pointer = PointerSpeed()
    private let store: ConfigStore
    private var saveTask: Task<Void, Never>?
    private var frontmost: String?
    private var observers: [NSObjectProtocol] = []

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Scurry")
        store = ConfigStore(url: dir.appendingPathComponent("config.json"))
        runner = ActionRunner { [engine] in engine.click($0) }
        config = store.load()
        engine.onAction = { [runner] in runner.run($0, button: $1, trigger: $2) }
        engine.attachDisplayLink()
        frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        pushProfile()

        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.frontmost = id; self?.pushProfile() }
        })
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
        guard shouldRun != isRunning else { return }
        engine.setRunning(shouldRun) { [weak self] running in
            Task { @MainActor in if self?.isRunning != running { self?.isRunning = running } }
        }
    }

    private func pushProfile() { engine.setProfile(config.resolved(for: frontmost)) }

    /// Leaves the Mac as it was found.
    func restorePointer() { pointer.apply(nil) }

    private func configChanged() {
        pushProfile()
        refresh()
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { saveNow() }
        }
    }

    func saveNow() {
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
