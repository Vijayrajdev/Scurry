import ScurryCore
import SwiftUI

/// Settings from a file, and what they'd change.
struct SettingsReview: Identifiable {
    let id = UUID()
    var title: String, new: AppConfig, old: AppConfig
    var changes: [AppConfig.Part] { new.differences(from: old) }
    /// Anything in the file that reaches beyond Scurry, once each.
    var abilities: [(symbol: String, text: String)] {
        var seen = Set<String>()
        return new.everyAction.compactMap { a in
            switch a {
            case .shortcut, .macro: (a.symbol, a.title)
            // In full, so nothing can hide past the end of a short label.
            case .openApp(let path, _), .openFile(let path): (a.symbol, L("Open \(path)"))
            case .openWebsite(let address): (a.symbol, L("Open \(address)"))
            case .typeText(let text): (a.symbol, L("Type “\(text.replacingOccurrences(of: "\n", with: " ⏎ "))”"))
            // The label comes from the file, so show which key it really is.
            case .key(let k): (a.symbol, L("Press \(k.label) (key \(k.keyCode)\(ModifierKey.allCases.filter { ModifierSet(flags: k.modifiers).contains($0.set) }.map { ", \($0.title)" }.joined()))"))
            default: nil
            }
        }.filter { seen.insert($0.1).inserted }
    }
}

extension AppConfig.Part {
    var title: String {
        switch self {
        case .buttons: L("Buttons")
        case .scrolling: L("Scrolling")
        case .pointer: L("Pointer")
        case .apps: L("Settings for apps")
        case .mice: L("Settings for each mouse")
        case .gestures: L("Gesture sensitivity")
        case .snapping: L("Window snapping")
        case .displays: L("Displays")
        case .keyboard: L("Keyboards")
        case .trackpad: L("Trackpad")
        case .logitech: L("Logitech extras")
        }
    }
}

struct ReviewSheet: View {
    var review: SettingsReview
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let changes = review.changes, abilities = review.abilities
        SheetFrame(title: review.title) {
            Text(changes.isEmpty ? "These settings are the same as yours, so nothing would change." : "This replaces your settings for:").foregroundStyle(Color.secondaryText)
            if !changes.isEmpty { Text(changes.map(\.title).formatted(.list(type: .and))).face(.headline).fixedSize(horizontal: false, vertical: true) }
            if !abilities.isEmpty {
                Text("Its buttons and keys can do all of this on your Mac. Continue only if you trust where the file came from.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(abilities, id: \.text) { a in
                            HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: a.symbol).frame(width: 20); Text(a.text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
                        }
                    }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                }.scrollIndicators(ScrollBars.visibility).sized(height: 170).background(Theme.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Text("Your current settings are kept under Earlier versions.").face(.callout).foregroundStyle(Color.secondaryText)
            HStack { Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Replace my settings") { model.replaceSettings(with: review.new); dismiss() }.disabled(changes.isEmpty) }
        }
    }
}

/// On the General page.
struct BackupCard: View {
    @EnvironmentObject var model: AppModel
    @Local var confirmsReset = false
    @Local var versions: [(date: Date, url: URL)] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your settings").face(.system(size: 15, weight: .semibold))
                Text("Save a copy, or move your settings to another Mac. Scurry shows you what will change before it replaces anything.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                Button("Export…", systemImage: "square.and.arrow.up") { model.exportSettings() }.buttonStyle(PillButtonStyle())
                Button("Import…", systemImage: "square.and.arrow.down") { model.importSettings() }.buttonStyle(PillButtonStyle())
                Menu {
                    ForEach(versions, id: \.url) { v in
                        Button(v.date.formatted(date: .abbreviated, time: .shortened)) { model.review(v.url, title: L("Go back to \(v.date.formatted(date: .abbreviated, time: .shortened))")) }
                    }
                } label: { Label("Earlier versions", systemImage: "clock.arrow.circlepath").pillLabel() }
                    .pillMenu().disabled(versions.isEmpty)
                Spacer()
                Button("Reset…", systemImage: "arrow.counterclockwise") { confirmsReset = true }.buttonStyle(PillButtonStyle())
            }
        }.card()
        .onAppear { versions = model.earlierVersions() }
        .onChange(of: model.config) { versions = model.earlierVersions() }
        .alert("Reset all settings?", isPresented: $confirmsReset) {
            Button("Reset", role: .destructive) { withAnimation(.smooth) { model.resetSettings() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your buttons, keys, scrolling, pointer, apps, mice and displays go back to how Scurry first came. Your current settings are kept under Earlier versions.") }
    }
}
