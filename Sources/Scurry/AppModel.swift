import AppKit
import Combine
import ScurryCore
import ServiceManagement
import SwiftUI

@MainActor final class AppModel: ObservableObject {
    enum Approval: Equatable { case none, approved(License), rejected(LicenseError) }
    enum Status { case active, paused, needsApproval, needsPermission, failed }

    @Published var config: AppConfig { didSet { if config != oldValue { configChanged() } } }
    @Published private(set) var approval = Approval.none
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
    /// True only where the private key matching this build is present.
    let isOwner = !AppModel.isTestCopy && !ownerPublicKey.isEmpty && (try? OwnerVault().publicKey()) == ownerPublicKey
    /// A copy built with `build-app.sh --test`. It acts like a new person's Mac, with its own settings and no Admin page.
    static let isTestCopy = Bundle.main.bundleIdentifier?.hasSuffix(".test") == true
    /// The test copy has a code of its own, so on the Admin page it's a separate person who can be removed.
    let deviceCode = DeviceCode.current().map { AppModel.isTestCopy ? DeviceCode.make(from: "test:" + $0) : $0 } ?? "unavailable"
    let engine = InputEngine()
    private let runner = ActionRunner()
    private let pointer = PointerSpeed()
    private let store: ConfigStore
    private let licenseURL: URL
    private let removalsURL: URL
    private var removals: RemovalList?
    private var nextCheck = Date.distantPast
    @Published private(set) var isChecking = false
    /// A request link the owner opened, waiting for the Admin page.
    @Published var openedRequest: String?
    private var lastCheck: Date {
        get {
            if let d = UserDefaults.standard.object(forKey: "approvalChecked") as? Date { return d }
            let now = Date(); UserDefaults.standard.set(now, forKey: "approvalChecked"); return now
        }
        set { UserDefaults.standard.set(newValue, forKey: "approvalChecked") }
    }
    private var saveTask: Task<Void, Never>?
    private var frontmost: String?
    private var observers: [NSObjectProtocol] = []

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(Self.isTestCopy ? "Scurry Test" : "Scurry")
        store = ConfigStore(url: dir.appendingPathComponent("config.json"))
        licenseURL = dir.appendingPathComponent("license.scurrylicense")
        removalsURL = dir.appendingPathComponent("removed.json")
        config = store.load()
        engine.onAction = { [runner] in runner.run($0) }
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
        // Notices a granted or revoked permission and an expired licence. A tap left behind
        // after permission is revoked can block input, so this check matters for safety.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        loadLicense()
    }

    var status: Status {
        guard case .approved = approval else { return .needsApproval }
        if !hasPermission { return .needsPermission }
        if isPaused { return .paused }
        return isRunning ? .active : .failed
    }

    private func refresh() {
        let trusted = AXIsProcessTrusted()
        if trusted != hasPermission { hasPermission = trusted }
        if case .approved(let l) = approval {
            if !l.isCurrent(at: Date()) { approval = .rejected(.expired) }
            else if let e = removalProblem(l) { approval = .rejected(e) }
        }
        if Date() > nextCheck { checkRemovals() }
        var approved = false
        if case .approved = approval { approved = true }
        pointer.apply(approved && !isPaused ? config.pointerSpeed : nil)
        let shouldRun = approved && trusted && !isPaused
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

    // MARK: Approval

    private func loadLicense() {
        if removals == nil, let data = try? Data(contentsOf: removalsURL) { removals = RemovalList.verified(data, publicKey: ownerPublicKey) }
        if let data = try? Data(contentsOf: licenseURL) { let a = check(data); if a != approval { withAnimation(.smooth) { approval = a } } }
        refresh()
    }

    /// The owner's own Mac holds the key, so it can't be shut out.
    private func removalProblem(_ l: License) -> LicenseError? {
        isOwner ? nil : RemovalPolicy.problem(for: l, list: removals, lastCheck: lastCheck, now: Date())
    }

    /// Looks for the newest removed list, about once an hour. Macs without a licence have nothing to check, so they stay offline.
    func checkRemovals() {
        guard !isOwner, !isChecking, FileManager.default.fileExists(atPath: licenseURL.path) else { nextCheck = Date() + 60; return }
        isChecking = true
        Task {
            let data = await RemovalFeed.download()
            isChecking = false
            guard let data, let list = RemovalList.verified(data, publicKey: ownerPublicKey), list.issued >= removals?.issued ?? 0 else { nextCheck = Date() + 600; return }
            nextCheck = Date() + 3600; lastCheck = Date()
            if list != removals { removals = list; try? PrivateFile.write(data, to: removalsURL) }
            loadLicense()
        }
    }

    /// Links from the approval web page. A request only fills in the Admin page; approving still takes a click.
    func open(_ url: URL) {
        guard url.scheme == "scurry" else { return }
        let text = url.absoluteString
        if TextCode.decodeLicense(text) != nil { requestedPage = .approval; importLicense(code: text) }
        else if TextCode.decodeRequest(text) == nil { message = "That link is damaged. Copy the whole message it came in, then paste it into Scurry." }
        else if isOwner { requestedPage = .admin; openedRequest = text }
        else if Self.isTestCopy, let real = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.vijayrajdev.scurry") {
            // Both copies are on the owner's Mac, and only one can receive links. Requests belong to the real app.
            NSWorkspace.shared.open([url], withApplicationAt: real, configuration: NSWorkspace.OpenConfiguration())
        }
        else { message = "That link is a request for the owner of Scurry, so it can't be opened here." }
    }

    private func check(_ data: Data) -> Approval {
        switch LicenseCodec.verify(data, publicKey: ownerPublicKey, device: deviceCode, now: Date()) {
        case .success(let l): removalProblem(l).map(Approval.rejected) ?? .approved(l)
        case .failure(let e): .rejected(e)
        }
    }

    func importLicense(from url: URL) {
        guard let data = try? Data(contentsOf: url) else { message = "That file could not be read."; return }
        importLicense(data)
    }

    func importLicense(code: String) {
        guard let data = TextCode.decodeLicense(code) else { message = "There is no approval in that text. Copy the owner's whole message and try again."; return }
        importLicense(data)
    }

    private func importLicense(_ data: Data) {
        let result = check(data)
        if case .rejected(let e) = result, e != .needsCheck { message = e.explanation; return }
        do { try PrivateFile.write(data, to: licenseURL) } catch { message = "The licence could not be saved: \(error.localizedDescription)"; return }
        withAnimation(.smooth) { approval = result }
        nextCheck = .distantPast
        refresh()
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

extension LicenseError {
    var explanation: String {
        switch self {
        case .unreadable: "This is not a valid Scurry licence file."
        case .badSignature: "This licence was not signed by the owner of Scurry, or it has been changed."
        case .wrongDevice: "This licence was issued for a different Mac."
        case .removed: "The owner has ended this Mac's approval. You can ask for a new one below."
        case .needsCheck: "Scurry hasn't been able to check your approval for \(RemovalPolicy.offlineDays) days. Connect to the internet to carry on."
        case .expired: "This licence has expired or is not valid yet. Ask the owner for a new one."
        }
    }
}
