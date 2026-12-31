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
    @Published var hidesSidebar = false

    /// Set while a request is waiting for the admin.
    @Published private(set) var pending: PendingRequest?
    @Published private(set) var isSending = false
    private var lastCheck = Date.distantPast
    private var pendingURL: URL { licenseURL.deletingLastPathComponent().appendingPathComponent("pending-request.json") }
    /// The 3D entrance plays once per window, not on every page change.
    var playedEntrance = false
    /// Set to open the window on a particular page.
    @Published var requestedPage: Page?
    /// True only where the private key matching this build is present.
    let isOwner = !ownerPublicKey.isEmpty && (try? OwnerVault().publicKey()) == ownerPublicKey
    let deviceCode = DeviceCode.current() ?? "unavailable"
    let engine = InputEngine()
    private let runner = ActionRunner()
    private let store: ConfigStore
    private let licenseURL: URL
    private var saveTask: Task<Void, Never>?
    private var frontmost: String?
    private var observers: [NSObjectProtocol] = []

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Scurry")
        store = ConfigStore(url: dir.appendingPathComponent("config.json"))
        licenseURL = dir.appendingPathComponent("license.scurrylicense")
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
        if case .approved(let l) = approval, !l.isCurrent(at: Date()) { approval = .rejected(.expired) }
        if pending != nil, Date().timeIntervalSince(lastCheck) > 60 { Task { await checkForAnswer(quietly: true) } }
        var approved = false
        if case .approved = approval { approved = true }
        let shouldRun = approved && trusted && !isPaused
        guard shouldRun != isRunning else { return }
        engine.setRunning(shouldRun) { [weak self] running in
            Task { @MainActor in if self?.isRunning != running { self?.isRunning = running } }
        }
    }

    private func pushProfile() { engine.setProfile(config.resolved(for: frontmost)) }

    private func configChanged() {
        pushProfile()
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
        if let data = try? Data(contentsOf: licenseURL) { approval = check(data) }
        pending = (try? Data(contentsOf: pendingURL)).flatMap { try? JSONDecoder().decode(PendingRequest.self, from: $0) }
        // The mailbox forgets requests after a month.
        if let sent = pending?.sent, Date().timeIntervalSince(sent) > 30 * 86_400 { cancelRequest() }
        refresh()
    }

    private func check(_ data: Data) -> Approval {
        switch LicenseCodec.verify(data, publicKey: ownerPublicKey, device: deviceCode, now: Date()) {
        case .success(let l): .approved(l)
        case .failure(let e): .rejected(e)
        }
    }

    /// Encrypts the request for the admin and leaves it in the mailbox.
    func sendRequest(_ request: ApprovalRequest) async {
        guard let url = Links.mailbox, !isSending else { return }
        isSending = true; defer { isSending = false }
        do {
            let (new, blob) = try PendingRequest.make(request, ownerKey: ownerMailboxKey)
            // Saved first: without the reply key an answer could never be opened.
            try PrivateFile.write(JSONEncoder().encode(new), to: pendingURL)
            do { try await Mailbox(url: url).send(id: new.id, blob: blob) } catch { try? FileManager.default.removeItem(at: pendingURL); throw error }
            lastCheck = Date()
            withAnimation(.smooth) { pending = new }
        } catch { message = error.localizedDescription }
    }

    func checkForAnswer(quietly: Bool = false) async {
        guard let url = Links.mailbox, let current = pending else { return }
        lastCheck = Date()
        do {
            guard let blob = try await Mailbox(url: url).check(id: current.id) else {
                if !quietly { message = "The admin hasn't answered yet. Scurry keeps checking while it is open." }
                return
            }
            importLicense(try current.open(blob))
            cancelRequest()
        } catch { if !quietly { message = error.localizedDescription } }
    }

    func cancelRequest() {
        try? FileManager.default.removeItem(at: pendingURL)
        withAnimation(.smooth) { pending = nil }
    }

    func importLicense(from url: URL) {
        guard let data = try? Data(contentsOf: url) else { message = "That file could not be read."; return }
        importLicense(data)
    }

    func importLicense(code: String) {
        guard let data = TextCode.decodeLicense(code) else { message = "There is no approval code in that text. Copy the owner's whole message and try again."; return }
        importLicense(data)
    }

    private func importLicense(_ data: Data) {
        let result = check(data)
        if case .rejected(let e) = result { message = e.explanation; return }
        do { try PrivateFile.write(data, to: licenseURL) } catch { message = "The licence could not be saved: \(error.localizedDescription)"; return }
        withAnimation(.smooth) { approval = result }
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
        case .expired: "This licence has expired or is not valid yet. Ask the owner for a new one."
        }
    }
}
