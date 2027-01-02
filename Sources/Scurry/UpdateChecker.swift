import Foundation
import ScurryCore
import Sparkle
import SwiftUI

/// Asks GitHub for the newest version number, and sends nothing about this Mac. Only Installer, below, goes online besides this.
@MainActor final class UpdateChecker: ObservableObject {
    enum State: Equatable { case idle, checking, upToDate, failed }

    static let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development"

    /// A newer version, if there is one.
    @Published private(set) var newer: AppVersion?
    @Published private(set) var state = State.idle
    @Published var isOn = UserDefaults.standard.object(forKey: "checksForUpdates") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "checksForUpdates")
            if isOn { checkIfDue() } else { newer = nil; state = .idle }
        }
    }
    /// The version whose card was put away on the Home page.
    @Published private var hidden = UserDefaults.standard.string(forKey: "hiddenUpdate")
    private var timer: Timer?
    /// False during the setup guide, so nothing goes online before someone has seen what Scurry does.
    var isReady: () -> Bool = { true }

    var card: AppVersion? { newer?.description == hidden ? nil : newer }
    func hideCard() { hidden = newer?.description; UserDefaults.standard.set(hidden, forKey: "hiddenUpdate") }

    func start() {
        // Shows a version found earlier, without asking again.
        if isOn { found(UserDefaults.standard.string(forKey: "latestVersion").flatMap(AppVersion.init)) }
        let t = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.checkIfDue() } }
        t.tolerance = 600
        RunLoop.main.add(t, forMode: .common)
        timer = t
        Task { try? await Task.sleep(for: .seconds(10)); checkIfDue() }
    }

    private func checkIfDue() {
        guard isOn, isReady(), Updates.isDue(last: UserDefaults.standard.object(forKey: "checkedForUpdates") as? Date) else { return }
        check()
    }

    func check() {
        guard state != .checking else { return }
        state = .checking
        Task {
            let latest = await Self.latest()
            if let latest {
                UserDefaults.standard.set(Date(), forKey: "checkedForUpdates")
                UserDefaults.standard.set(latest.description, forKey: "latestVersion")
                found(latest)
            }
            state = latest == nil ? .failed : .upToDate
        }
    }

    private func found(_ latest: AppVersion?) {
        guard let latest, let mine = AppVersion(Self.current) else { return }
        newer = latest > mine ? latest : nil
    }

    private static func latest() async -> AppVersion? {
        // Nothing is kept: no cookies, no cache.
        let setup = URLSessionConfiguration.ephemeral
        setup.timeoutIntervalForRequest = 15; setup.timeoutIntervalForResource = 30
        setup.httpCookieStorage = nil; setup.urlCache = nil
        var request = URLRequest(url: Links.latestVersion)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // Otherwise macOS adds its own version here.
        request.setValue("Scurry", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: setup, delegate: SameHost(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return Updates.version(in: data)
    }

    /// GitHub may point to a renamed project, but never follow it to another site.
    private final class SameHost: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
            request.url?.scheme == "https" && request.url?.host == Links.latestVersion.host ? request : nil
        }
    }
}

/// Downloads and installs a new version, but only when someone clicks Update. It never looks for one by itself.
/// The download has to carry the signature of Scurry's own key, or Sparkle refuses it.
@MainActor enum Installer {
    private static var sparkle: SPUStandardUpdaterController?
    /// Homebrew keeps its own record of what it installed, so those Macs keep updating with Homebrew.
    static let usesHomebrew = ["/opt/homebrew", "/usr/local"].contains { FileManager.default.fileExists(atPath: $0 + "/Caskroom/scurry") }
    static let command = "brew upgrade scurry"
    static func update() {
        guard Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") != nil else { NSWorkspace.shared.open(Links.download); return }
        if sparkle == nil {
            sparkle = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
            sparkle?.updater.sendsSystemProfile = false
        }
        NSApp.activate()
        sparkle?.checkForUpdates(nil)
    }
}

/// Update, or the Homebrew command on Macs that got Scurry that way.
struct UpdateButton: View {
    var version: AppVersion
    @Local var isCopied = false
    var body: some View {
        if Installer.usesHomebrew {
            Button(isCopied ? "Copied" : "Copy the Homebrew command", systemImage: isCopied ? "checkmark" : "doc.on.doc") {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Installer.command, forType: .string); isCopied = true
            }.buttonStyle(PillButtonStyle(prominent: true)).help(Installer.command)
        } else { Button("Update to \(version.description)", systemImage: "arrow.down") { Installer.update() }.buttonStyle(PillButtonStyle(prominent: true)) }
    }
}

/// On the Home page, until it's put away or Scurry is updated.
struct UpdateCard: View {
    @ObservedObject var updates: UpdateChecker
    var body: some View {
        if let v = updates.card {
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.circle.fill").face(.system(size: 24, weight: .bold)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scurry \(v.description) is available").face(.headline)
                    Text("You have \(UpdateChecker.current). Your settings stay.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Button("Later") { withAnimation(.smooth) { updates.hideCard() } }.buttonStyle(PillButtonStyle())
                UpdateButton(version: v)
            }.card()
        }
    }
}

/// On the General page.
struct VersionCard: View {
    @ObservedObject var updates: UpdateChecker
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Scurry \(UpdateChecker.current)").face(.system(size: 15, weight: .semibold))
                    Text(status).foregroundStyle(Color.secondaryText).contentTransition(.opacity)
                }
                Spacer(minLength: 12)
                if let v = updates.newer {
                    UpdateButton(version: v)
                } else {
                    Button("Check now", systemImage: "arrow.clockwise") { updates.check() }.buttonStyle(PillButtonStyle()).disabled(updates.state == .checking)
                }
            }
            Divider()
            Toggle(isOn: $updates.isOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tell me about new versions")
                    Text("Once a day, Scurry asks GitHub for the newest version number. It sends nothing about you, and installs a version only when you click Update.").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
            }.toggleStyle(TrailingSwitchStyle())
        }.card()
    }
    private var status: String {
        if let v = updates.newer { return L("Version \(v.description) is available.") }
        return switch updates.state {
        case .idle: L("Made for macOS 14 or later.")
        case .checking: L("Checking…")
        case .upToDate: L("You have the latest version.")
        case .failed: L("Couldn't reach GitHub. Try again later.")
        }
    }
}

/// The version in the footer and the menu bar panel. It becomes a link when there's a newer one.
struct VersionLabel: View {
    @ObservedObject var updates: UpdateChecker
    var body: some View {
        if let v = updates.newer {
            Button { if Installer.usesHomebrew { NSWorkspace.shared.open(Links.download) } else { Installer.update() } } label: {
                Label("Get \(v.description)", systemImage: "arrow.down.circle.fill").fontWeight(.semibold).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(Theme.fill, in: Capsule()).contentShape(Capsule())
            }.buttonStyle(.plain).help("You have \(UpdateChecker.current). Click to get the new one.")
        } else {
            Text("Version \(UpdateChecker.current)").foregroundStyle(Color.secondaryText)
        }
    }
}
