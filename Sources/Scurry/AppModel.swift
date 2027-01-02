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
    @Published var isPaused = false { didSet { if isPaused { runner.cancelAll() }; updateMice(); refresh(); displays.settingsChanged(); keyboards.settingsChanged(); trackpad.settingsChanged(); logitech.settingsChanged() } }
    @Published private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @Published var message: String?
    @Published var isFullScreen = false
    @Published var showsMenuBarIcon = !UserDefaults.standard.bool(forKey: "hidesMenuBarIcon") {
        didSet { UserDefaults.standard.set(!showsMenuBarIcon, forKey: "hidesMenuBarIcon") }
    }

    /// How large Scurry's own words and controls are.
    @Published var looks = Looks.saved { didSet { looks.apply() } }
    @Published var textSize = TextSize(rawValue: UserDefaults.standard.double(forKey: "textSize")) ?? .standard {
        didSet { UserDefaults.standard.set(textSize.rawValue, forKey: "textSize") }
    }

    /// True until someone finishes or skips the first-run guide.
    @Published var showsGuide: Bool { didSet { UserDefaults.standard.set(!showsGuide, forKey: "finishedGuide"); keyboards.settingsChanged(); trackpad.settingsChanged() } }

    /// The mouse whose settings the pages show. nil is every mouse.
    @Published var editedMouse: MouseID?
    /// Other running apps that change what a mouse does.
    @Published private(set) var otherMouseApps: [String] = []
    /// Running apps that smooth scrolling themselves, by identifier.
    @Published private(set) var selfScrolling: [String: String] = [:]
    /// Settings waiting for a yes before they replace the current ones.
    @Published var review: SettingsReview?

    /// Set to open the window on a particular page.
    @Published var requestedPage: Page?
    let engine = InputEngine()
    let updates = UpdateChecker()
    private(set) lazy var displays = DisplayController(model: self)
    private(set) lazy var keyboards = KeyboardController(model: self) { [runner, practice] action, button, trigger in
        if let report = practice.withLock({ $0 }) { report(action, button, trigger) } else { runner.run(action, button: button, trigger: trigger) }
    } insert: { [runner] in runner.insert($0, back: $1) }
    private(set) lazy var trackpad = TrackpadController(model: self, runner: runner)
    private(set) lazy var logitech = LogitechController(model: self) { [runner] in runner.run($0) }
    private let runner: ActionRunner
    private let pointer = PointerSpeed()
    private let outline = SnapOutline()
    private let guide = GestureGuide()
    private var watcher: DeviceWatcher?
    private var ticks = 0, timer: Timer?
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
        var loaded = store.load()
        // Buttons made before apps were remembered by their identifier.
        loaded.changeActions { if case .openApp(let p, nil) = $0 { .openApp(path: p, bundleID: Bundle(path: p)?.bundleIdentifier) } else { $0 } }
        config = loaded
        engine.onAction = { [runner, practice] action, button, trigger in
            if let report = practice.withLock({ $0 }) { report(action, button, trigger) } else { runner.run(action, button: button, trigger: trigger) }
        }
        engine.onZoom = { [runner] in runner.run($0 ? .zoomIn : .zoomOut) }
        engine.onAim = { [runner, practice, outline] position in
            if practice.withLock({ $0 }) == nil || position == nil { runner.aim(position) { outline.show($0) } }
        }
        engine.onGuide = { [weak self] hint in
            DispatchQueue.main.async { MainActor.assumeIsolated { if let self { self.guide.show(hint, zoom: self.textSize.rawValue) } } }
        }
        runner.onDisplay = { [displays] in displays.handle($0) }
        runner.onSnippets = { [weak self] in self?.keyboards.showSnippets() }
        engine.attachDisplayLink()
        frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        pushProfile()

        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            // System Settings can change the pointer too, so make sure of it after switching apps.
            MainActor.assumeIsolated { self?.frontmost = id; self?.pushProfile(); self?.updateMice(); self?.displays.lookAtApp(); self?.keyboards.appChanged(id); self?.trackpad.appChanged(id) }
        })
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.lookAtRunningApps() }
            })
        }
        lookAtRunningApps()
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [engine] _ in engine.refreshWindows() })
        // The button could come up while nobody is looking, so never leave the pointer held.
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self, engine] _ in engine.forgetButtons(); MainActor.assumeIsolated { self?.keyboards.letGo() } })
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.engine.attachDisplayLink() }
        })
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.updateMice(); self?.keyboards.look(); self?.trackpad.woke(); self?.logitech.woke() } })
        }
        watcher = DeviceWatcher { [weak self] in self?.updateMice(); self?.trackpad.look(); self?.logitech.look() }
        // macOS says when someone changes Accessibility settings, a moment before the answer changes.
        observers.append(DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                for wait in [0.1, 0.5, 1.5] { try? await Task.sleep(for: .seconds(wait)); self?.refresh() }
            }
        })
        updateMice()
        refresh()
        updates.isReady = { [weak self] in self?.showsGuide == false }
        updates.start()
        displays.start()
        keyboards.start()
        trackpad.appChanged(frontmost)
        trackpad.look()
        logitech.settingsChanged()
    }

    var status: Status {
        if !hasPermission { return .needsPermission }
        if isPaused { return .paused }
        return isRunning ? .active : .failed
    }

    private func refresh() {
        let trusted = AXIsProcessTrusted()
        keepLooking(every: trusted ? 5 : 2)
        if trusted != hasPermission { hasPermission = trusted; displays.settingsChanged(); keyboards.settingsChanged(); trackpad.settingsChanged(); logitech.settingsChanged() }
        let shouldRun = trusted && !isPaused
        guard shouldRun != isRunning else { engine.refreshWindows(); return }
        engine.setRunning(shouldRun) { [weak self] running in
            Task { @MainActor in if self?.isRunning != running { self?.isRunning = running } }
        }
    }

    /// Notices a granted or revoked permission even if macOS says nothing. A tap left behind
    /// after permission is revoked can block input, so this check matters for safety.
    private func keepLooking(every seconds: Double) {
        guard timer?.timeInterval != seconds else { return }
        timer?.invalidate()
        let t = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = seconds * 0.4
        RunLoop.main.add(t, forMode: .common); timer = t
    }

    private func tick() {
        refresh()
        // macOS says when a mouse comes or goes. This is only in case it ever doesn't.
        ticks += 1
        if ticks.isMultiple(of: 12) { updateMice(); keyboards.look(); trackpad.look() }
    }

    /// Sets the pointer for every connected mouse, and lets go of its buttons if one has gone.
    private func updateMice() {
        if engine.mice.setConnected(pointer.apply(isPaused ? nil : config.pointer(for:))) { engine.forgetButtons() }
    }

    private func pushProfile() {
        // macOS's own natural scrolling turns the wheel's numbers around.
        engine.setSettings(config.inputSettings(front: frontmost, flipped: UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true, scrollsByItself: Set(selfScrolling.keys)))
        runner.setSnapping(.init(underPointer: config.snapsUnderPointer, cycles: config.snapCycles, gap: config.snapGap))
    }

    /// Leaves the Mac as it was found.
    func handBack() { engine.shutDown(); pointer.apply(nil); displays.shutDown(); keyboards.shutDown(); trackpad.shutDown(); logitech.stop() }

    /// The monitor brightness chosen for the app in front.
    var frontBrightness: Double? { frontmost.flatMap { id in config.appProfiles.first { $0.bundleID == id }?.brightness } }

    private func configChanged() {
        pushProfile()
        updateMice()
        displays.settingsChanged()
        keyboards.settingsChanged()
        trackpad.settingsChanged()
        logitech.settingsChanged()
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
        do { try store.save(config) } catch { message = L("Your settings could not be saved: \(error.localizedDescription)") }
    }

    /// Opens the window on a page.
    func openPage(_ p: Page) { requestedPage = p; showWindow?() }
    /// Set by whoever has the window.
    var showWindow: (() -> Void)?

    // MARK: Links

    /// Links do nothing until someone has allowed them once.
    @Published var allowsLinks = UserDefaults.standard.bool(forKey: "allowsLinks") { didSet { UserDefaults.standard.set(allowsLinks, forKey: "allowsLinks") } }
    private var isAskingAboutLinks = false
    func open(_ url: URL) {
        guard !showsGuide, !isAskingAboutLinks else { return }
        guard let c = LinkCommand(url) else { message = L("Scurry doesn't understand that link."); openPage(.shortcuts); return }
        if !allowsLinks {
            isAskingAboutLinks = true; defer { isAskingAboutLinks = false }
            let a = NSAlert()
            a.messageText = L("Let links control Scurry?")
            a.informativeText = L("Something opened a Scurry link. Links let Apple's Shortcuts change your displays or pause Scurry. Websites can open links too. They can't read anything, run anything or change your settings for the mouse and keyboard.")
            a.addButton(withTitle: L("Don't Allow")); a.addButton(withTitle: L("Allow"))
            NSApp.activate()
            guard a.runModal() == .alertSecondButtonReturn else { return }
            allowsLinks = true
        }
        if case .pause(let on) = c { isPaused = on ?? !isPaused; return }
        if let problem = displays.follow(c) { Problem.show(L("The link didn't work"), problem) }
    }

    // MARK: System

    func requestPermission() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func setLaunchAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { message = L("Launch at login could not be changed: \(error.localizedDescription)") }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Clears the login item and everything Scurry has saved, shows the app so it can go to the Trash, and quits.
    func removeData() {
        saveTask?.cancel()
        runner.cancelAll()
        displays.restoreTuned()
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            try data.removeFolder()
        } catch { message = L("Scurry's data could not be removed: \(error.localizedDescription)"); return }
        isRemoved = true
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        NSApp.terminate(nil)
    }
    /// The last thing before quitting.
    func finishRemoving() { if isRemoved { data.removePreferences() } }

    // MARK: Profiles

    /// The settings for an app, or for every app, on the mouse being edited.
    func profile(_ id: UUID?) -> Binding<Profile> {
        Binding(get: { [self] in config.profile(app: config.appProfiles.first { $0.id == id }, mouse: editedMouse) }, set: { [self] in config.setProfile($0) })
    }

    // MARK: Other apps

    private func lookAtRunningApps() {
        let apps = NSWorkspace.shared.runningApplications.map { (id: $0.bundleIdentifier, name: $0.localizedName, url: $0.activationPolicy == .regular ? $0.bundleURL : nil) }
        Task {
            // Reading each app's own description is for another thread.
            let found = await Task.detached(priority: .utility) { () -> (mouse: [String], display: [String], keyboard: [String], scrolling: [String: String]) in
                var scrolling: [String: String] = [:]
                for a in apps {
                    guard let id = a.id, let url = a.url else { continue }
                    let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist"))
                    if OtherApps.scrollsByItself(id, category: info?["LSApplicationCategoryType"] as? String) { scrolling[id] = a.name ?? id }
                }
                return (OtherApps.mouseApps(running: apps.map { ($0.id, $0.name) }), OtherApps.displayApps(running: apps.map(\.name)), OtherApps.keyboardApps(running: apps.map(\.id)), scrolling)
            }.value
            if otherMouseApps != found.mouse { otherMouseApps = found.mouse; logitech.settingsChanged() }
            displays.otherAppsChanged(found.display)
            keyboards.otherAppsChanged(found.keyboard)
            if selfScrolling != found.scrolling { selfScrolling = found.scrolling; pushProfile() }
        }
    }

    /// Runs a macro that's still being written. Once more stops it.
    func test(_ steps: [MacroStep]) { runner.run(.macro(steps), button: -1, trigger: .click) }

    // MARK: Backup

    func exportSettings() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]; panel.nameFieldStringValue = "Scurry settings.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try SettingsFile.write(config, to: url) } catch { message = L("The settings could not be exported: \(error.localizedDescription)") }
    }
    func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url { review(url, title: L("Import settings")) }
    }
    func earlierVersions() -> [(date: Date, url: URL)] { store.earlierVersions() }

    /// Shows what a file would change. Nothing happens until someone agrees.
    func review(_ url: URL, title: String) {
        do { review = SettingsReview(title: title, new: try SettingsFile.read(url), old: config) } catch {
            message = switch error as? SettingsFile.Problem {
            case .newer: L("That file is from a newer version of Scurry. Update Scurry first. Your settings haven't changed.")
            case .tooBig: L("That file is too big to be Scurry settings. Your settings haven't changed.")
            default: L("That file isn't Scurry settings, or it's damaged. Your settings haven't changed.")
            }
        }
    }
    func resetSettings() { replaceSettings(with: AppConfig()) }
    func replaceSettings(with new: AppConfig) {
        saveTask?.cancel()
        runner.cancelAll()
        saveNow()
        store.keepVersion(always: true)
        editedMouse = nil
        var new = new
        var screens = new.displays; screens.keepOriginals(from: config.displays); new.displays = screens
        let old = config.keyboard
        config = new
        // Keys from a file could make typing hard, so they go back unless someone says yes.
        if KeySafety.isRisky(new.keyboard.keyboards.flatMap(\.all)), new.keyboard != old { keyboards.ask(old) }
    }
}
