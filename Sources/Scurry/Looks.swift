import AppKit
import ScurryCore
import SwiftUI

/// Light or dark, for all of Scurry's windows.
enum Looks: String, CaseIterable {
    case mac, light, dark
    var title: String { switch self { case .mac: L("Match the Mac"); case .light: L("Light"); case .dark: L("Dark") } }
    var symbol: String { switch self { case .mac: "circle.lefthalf.filled"; case .light: "sun.max"; case .dark: "moon" } }
    static var saved: Looks { UserDefaults.standard.string(forKey: "appearance").flatMap(Looks.init) ?? .mac }
    @MainActor func apply() {
        UserDefaults.standard.set(rawValue, forKey: "appearance")
        NSApp.appearance = switch self { case .mac: nil; case .light: NSAppearance(named: .aqua); case .dark: NSAppearance(named: .darkAqua) }
    }
}

/// The language of Scurry's words. macOS reads it when an app opens, and keeps the same choice
/// under System Settings > General > Language & Region.
@MainActor enum Language {
    static let all = ["en", "zh-Hans", "fr", "de", "hi", "ja", "es", "ta"]
    /// Each in its own words, so people find theirs whatever Scurry speaks now.
    static func name(_ code: String) -> String {
        let l = Locale(identifier: code), n = l.localizedString(forIdentifier: code) ?? code
        return n.prefix(1).uppercased(with: l) + n.dropFirst()
    }
    private static let key = "AppleLanguages"
    /// nil follows the Mac.
    static var chosen: String? {
        guard let id = Bundle.main.bundleIdentifier, let first = (UserDefaults.standard.persistentDomain(forName: id)?[key] as? [String])?.first else { return nil }
        return all.first { first == $0 || first.hasPrefix($0 + "-") }
    }
    static func choose(_ code: String?) {
        guard code != chosen else { return }
        let before = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[key]
        let a = NSAlert()
        a.messageText = L("Scurry has to open again to change its language.")
        a.informativeText = L("Your settings stay.")
        a.addButton(withTitle: L("Open Again")); a.addButton(withTitle: L("Cancel"))
        guard a.runModal() == .alertFirstButtonReturn else { return }
        if let code { UserDefaults.standard.set([code], forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        UserDefaults.standard.set(true, forKey: "opensWindowOnce")
        if !openAgain() { UserDefaults.standard.set(before, forKey: key); UserDefaults.standard.removeObject(forKey: "opensWindowOnce"); NSSound.beep() }
    }
    /// A tiny helper waits until this copy has closed, then opens Scurry. Two copies never run together.
    private static func openAgain() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "n=0; while kill -0 \"$1\" 2>/dev/null && [ $n -lt 100 ]; do sleep 0.1; n=$((n+1)); done; exec /usr/bin/open \"$2\"", "sh", String(getpid()), Bundle.main.bundlePath]
        guard (try? p.run()) != nil else { return false }
        NSApp.terminate(nil)
        return true
    }
}

/// Light or dark, and the language, beside each other in the footer.
struct LookButtons: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 2) {
            Menu { Picker("Appearance", selection: $model.looks) { ForEach(Looks.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) } }.pickerStyle(.inline).labelsHidden() }
                label: { icon(model.looks.symbol) }.help("Appearance").accessibilityLabel("Appearance").accessibilityValue(model.looks.title)
            Menu { LanguagePicker().pickerStyle(.inline).labelsHidden() }
                label: { icon("globe") }.help("Language").accessibilityLabel("Language").accessibilityValue(Language.chosen.map(Language.name) ?? L("Match the Mac"))
        }.menuStyle(.button).buttonStyle(TileButtonStyle()).menuIndicator(.hidden).fixedSize()
    }
    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).face(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText).sized(width: 28, height: 28).contentShape(Circle())
    }
}

struct LanguagePicker: View {
    var body: some View {
        Picker("Language", selection: Binding(get: { Language.chosen }, set: { c in DispatchQueue.main.async { Language.choose(c) } })) {
            Text("Match the Mac").tag(String?.none)
            Divider()
            ForEach(Language.all, id: \.self) { Text(verbatim: Language.name($0)).tag(String?.some($0)) }
        }
    }
}
