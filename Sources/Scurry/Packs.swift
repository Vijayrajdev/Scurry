import AppKit
import ScurryCore
import SwiftUI

/// Ready-made buttons for a few apps, on the Apps page.
struct PacksCard: View {
    @EnvironmentObject var model: AppModel
    @Local var showing: AppPack? = nil
    static let all: [AppPack] = (Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "Packs") ?? []).compactMap { (try? Data(contentsOf: $0)).flatMap(AppPack.read) }.sorted { $0.name < $1.name }
    static func installed(_ p: AppPack) -> (id: String, url: URL)? {
        for id in p.bundleIDs { if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { return (id, url) } }
        return nil
    }
    var body: some View {
        if !Self.all.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ready-made buttons").face(.system(size: 15, weight: .semibold))
                    Text("Side-button gestures for apps people use every day. Scurry shows you each one before it adds anything.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Self.all) { p in
                    let app = Self.installed(p), isAdded = model.config.packs.contains { $0.id == p.id }
                    HStack(spacing: 12) {
                        Group { if let app { Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable() } else { Image(systemName: "app.dashed").resizable().scaledToFit().padding(5).foregroundStyle(Color.secondaryText) } }.sized(width: 30, height: 30).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) { Text(p.name).face(.headline); Text(L(key: p.summary)).face(.callout).foregroundStyle(Color.secondaryText).lineLimit(2) }
                        Spacer(minLength: 0)
                        if isAdded { Button("Remove") { withAnimation(.smooth) { model.config.remove(pack: p.id) } }.buttonStyle(PillButtonStyle()).accessibilityLabel("Remove the buttons for \(p.name)") }
                        else if app != nil { Button("Look…") { showing = p }.buttonStyle(PillButtonStyle()).accessibilityLabel("Look at the buttons for \(p.name)") }
                        else { Text("Not on this Mac").face(.callout).foregroundStyle(Color.secondaryText) }
                    }
                }
            }.card().sheet(item: $showing) { PackSheet(pack: $0) }
        }
    }
}

private struct PackSheet: View {
    var pack: AppPack
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    /// Own choices stay unless someone asks for the pack's.
    @Local var replaces = Set<String>()
    var body: some View {
        let app = PacksCard.installed(pack), clashes = Set(app.map { model.config.conflicts(pack, app: $0.id) }?.map(\.id) ?? [])
        SheetFrame(title: pack.name, width: 520) {
            Text("These work only while \(pack.name) is in front. They press the app's usual shortcuts, so they won't fit if you've changed those.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(pack.items) { i in
                        HStack(spacing: 10) {
                            Text("\(buttonName(i.button)), \(i.trigger.title)").foregroundStyle(Color.secondaryText).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            VStack(alignment: .trailing, spacing: 2) {
                                HStack(spacing: 8) { Text(L(key: i.name)); if case .key(let k) = i.action { KeyCap(text: k.label) } }
                                if clashes.contains(i.id) { Toggle("Replace mine", isOn: Binding(get: { replaces.contains(i.id) }, set: { if $0 { replaces.insert(i.id) } else { replaces.remove(i.id) } })).toggleStyle(.checkbox).face(.callout) }
                            }
                        }
                    }
                }.padding(14)
            }.scrollIndicators(ScrollBars.visibility).sized(height: 300).background(Theme.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            if !clashes.isEmpty { Text("You already use some of these. Yours stay unless you choose Replace mine.").face(.callout).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Text("You can take them all out again with one click.").face(.callout).foregroundStyle(Color.secondaryText)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(PillButtonStyle())
                Button("Add") {
                    if let app { withAnimation(.smooth) { model.config.add(pack, app: app.id, name: appName(app.url.path), keeping: clashes.subtracting(replaces)) } }
                    dismiss()
                }.buttonStyle(PillButtonStyle(prominent: true)).disabled(app == nil || clashes.subtracting(replaces).count == pack.items.count)
            }
        }
    }
}

/// macOS lets only its own Shortcuts app change a Focus, so this helps to make one.
struct FocusSheet: View {
    var done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Local var names: [String]? = nil
    @Local var name = ""
    var body: some View {
        SheetFrame(title: L("Do Not Disturb")) {
            Text("macOS lets only its Shortcuts app change a Focus. Make a Shortcut once, and Scurry runs it.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                step(1, "Open Shortcuts and make a new Shortcut.")
                step(2, "Add the action Set Focus, and choose Toggle Do Not Disturb.")
                step(3, "Name it, come back here and pick it.")
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Theme.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack {
                Button("Open Shortcuts") { NSWorkspace.shared.open(URL(string: "shortcuts://create-shortcut")!) }.buttonStyle(PillButtonStyle())
                Spacer()
                Picker("Shortcut", selection: $name) { Text("Pick it here").tag(""); ForEach(names ?? [], id: \.self) { Text($0).tag($0) } }.labelsHidden().fixedSize().quiet()
                Button("Look again", systemImage: "arrow.clockwise") { look() }.labelStyle(.iconOnly).buttonStyle(PillButtonStyle())
            }
            HStack { Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(PillButtonStyle())
                Button("Save") { done(name); dismiss() }.buttonStyle(PillButtonStyle(prominent: true)).disabled(name.isEmpty)
            }
        }.onAppear(perform: look)
    }
    private func look() { Task { names = await Task.detached { Shortcuts.list() }.value; if name.isEmpty, let n = names?.first(where: { $0.localizedCaseInsensitiveContains("disturb") || $0.localizedCaseInsensitiveContains("focus") }) { name = n } } }
    private func step(_ n: Int, _ t: LocalizedStringKey) -> some View { HStack(alignment: .firstTextBaseline, spacing: 10) { Text("\(n)").face(.headline).monospacedDigit(); Text(t).fixedSize(horizontal: false, vertical: true) } }
}
