import AppKit
import Carbon.HIToolbox
import IOKit.hidsystem
import ScurryCore
import SwiftUI

/// The Caps Lock light and what it does. macOS keeps it, so Scurry asks macOS to change it.
enum CapsLock {
    static func toggle() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var connect = io_connect_t(), isOn = false
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect) == KERN_SUCCESS else { return }
        defer { IOServiceClose(connect) }
        guard IOHIDGetModifierLockState(connect, Int32(kIOHIDCapsLockState), &isOn) == KERN_SUCCESS else { return }
        IOHIDSetModifierLockState(connect, Int32(kIOHIDCapsLockState), !isOn)
    }
}

/// Layouts and languages turned on in System Settings. macOS allows these calls only on the main thread.
@MainActor final class InputSources {
    struct Source: Identifiable, Hashable { var id: String, name: String }
    /// What was in use before a keyboard brought its own, and who brought it.
    private var before: String?, owner: KeyboardID?, used: String?

    private static func text(_ s: TISInputSource, _ key: CFString) -> String? {
        TISGetInputSourceProperty(s, key).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
    }
    private static func found(_ filter: [CFString: Any]) -> [TISInputSource] {
        TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource] ?? []
    }
    static func all() -> [Source] {
        found([kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as Any, kTISPropertyInputSourceIsSelectCapable: true]).compactMap { s in
            guard let id = text(s, kTISPropertyInputSourceID), let name = text(s, kTISPropertyLocalizedName) else { return nil }
            return Source(id: id, name: name)
        }
    }
    private static var current: String? { text(TISCopyCurrentKeyboardInputSource().takeRetainedValue(), kTISPropertyInputSourceID) }
    private static func select(_ id: String) -> Bool {
        found([kTISPropertyInputSourceID: id]).first.map { TISSelectInputSource($0) == noErr } ?? false
    }

    func use(_ id: String, for k: KeyboardID) {
        let now = Self.current
        guard now != id, Self.select(id) else { return }
        // Keep the first one, so several keyboards in a row still lead back to it.
        if before == nil { before = now }
        owner = k; used = id
    }
    func changed(from old: [KeyboardID], to new: [KeyboardID], _ c: KeyboardConfig) {
        func wanted(_ k: KeyboardID) -> String? { c.keyboards.first { $0.keyboard == k }?.inputSource }
        if let k = new.first(where: { !old.contains($0) && wanted($0) != nil }), let id = wanted(k) { use(id, for: k); return }
        guard let o = owner, !new.contains(o) else { return }
        // Its keyboard has gone. If someone has changed the language since, leave it.
        let back = before, mine = used
        owner = nil; before = nil; used = nil
        guard Self.current == mine else { return }
        if let k = new.first(where: { wanted($0) != nil }), let id = wanted(k) { use(id, for: k) } else if let back { _ = Self.select(back) }
    }
}

/// An ordinary Mac menu at the pointer. macOS handles its keys, so Scurry doesn't see them.
@MainActor final class SnippetMenu: NSObject {
    private var pick: ((Snippet) -> Void)?, manage: (() -> Void)?, all: [Snippet] = []
    func show(_ snippets: [Snippet], pick: @escaping (Snippet) -> Void, manage: @escaping () -> Void) {
        self.pick = pick; self.manage = manage; all = snippets
        let menu = NSMenu()
        for (i, s) in snippets.enumerated() {
            let item = NSMenuItem(title: s.title, action: #selector(chosen(_:)), keyEquivalent: i < 9 ? "\(i + 1)" : "")
            item.keyEquivalentModifierMask = []; item.target = self; item.tag = i
            item.toolTip = String(s.text.prefix(300))
            menu.addItem(item)
        }
        if snippets.isEmpty { menu.addItem(withTitle: L("You have no snippets yet"), action: nil, keyEquivalent: "") }
        menu.addItem(.separator())
        let edit = NSMenuItem(title: L("Edit snippets…"), action: #selector(edit), keyEquivalent: ""); edit.target = self
        menu.addItem(edit)
        // After this call has finished, because a menu keeps hold of whoever opens it.
        DispatchQueue.main.async { menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
    }
    @objc private func chosen(_ item: NSMenuItem) { if all.indices.contains(item.tag) { pick?(all[item.tag]) } }
    @objc private func edit() { manage?() }
}

/// Text to put in from a menu.
struct SnippetsPage: View {
    @EnvironmentObject var model: AppModel
    @Local var editing: Snippet? = nil
    var body: some View {
        let all = model.config.keyboard.snippets, hasKey = model.config.keyboard.opensSnippets
        PageStack {
            PageHeader(title: L("Snippets"), subtitle: L("Text you use often, one menu away."))
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Your snippets").face(.system(size: 15, weight: .semibold))
                    Spacer()
                    Button("Add a snippet…") { editing = Snippet(name: "", text: "") }.buttonStyle(PillButtonStyle(prominent: true)).disabled(all.count >= KeyboardConfig.limit)
                }
                if all.isEmpty { Text("None yet. Add your address, a reply you send often, or today's date.").foregroundStyle(Color.secondaryText) }
                VStack(spacing: 0) { ForEach(Array(all.enumerated()), id: \.element.id) { i, s in
                    if i > 0 { Divider() }
                    HStack(spacing: 12) {
                        if i < 9 { KeyCap(text: "\(i + 1)") } else { Color.clear.frame(width: 28, height: 1) }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.title).lineLimit(1)
                            Text(s.text.replacingOccurrences(of: "\n", with: " ")).face(.callout).foregroundStyle(Color.secondaryText).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Button("Move up", systemImage: "chevron.up") { withAnimation(.smooth) { model.config.keyboard.snippets.swapAt(i, i - 1) } }.labelStyle(.iconOnly).buttonStyle(.plain).disabled(i == 0).opacity(i == 0 ? 0.3 : 1)
                        Button("Edit…") { editing = s }.quiet().accessibilityLabel("Edit \(s.title)")
                        Button("Remove \(s.title)", systemImage: "minus.circle") { withAnimation(.smooth) { model.config.keyboard.snippets.removeAll { $0.id == s.id } } }.labelStyle(.iconOnly).buttonStyle(.plain)
                    }.padding(.vertical, 8)
                } }
            }.card()
            VStack(alignment: .leading, spacing: 12) {
                Text("How to open them").face(.system(size: 15, weight: .semibold))
                if hasKey { Label("You've set a key or a button for this. Press it, then choose a snippet or press its number.", systemImage: "checkmark.circle").fixedSize(horizontal: false, vertical: true) }
                else {
                    HStack(spacing: 14) {
                        Text("Scurry opens the list at the pointer when you press a shortcut.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("Use ⌃⌥V") { withAnimation(.smooth) { model.config.keyboard.shortcuts.append(KeyShortcut(KeyCombo(keyCode: 9, modifiers: KeyModifier.control | KeyModifier.option, label: "⌃⌥V"), .system(.snippets))) } }
                            .buttonStyle(PillButtonStyle(prominent: true)).disabled(model.config.keyboard.conflict(KeyShortcut(KeyCombo(keyCode: 9, modifiers: KeyModifier.control | KeyModifier.option, label: ""), .system(.snippets))) != nil)
                    }
                    Text("You can also choose Show my snippets for the Scurry key, a shortcut or a mouse button.").face(.callout).foregroundStyle(Color.secondaryText)
                }
                Divider()
                HStack(spacing: 14) {
                    Text("To swap short forms as you type, use macOS's own Text Replacements. An app would have to watch your typing to do that, and Scurry never does.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Open Keyboard settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!) }.buttonStyle(PillButtonStyle())
                }
            }.card()
        }
        .disabled(!model.config.keyboard.isOn)
        .sheet(item: $editing) { s in
            SnippetEditor(snippet: s) { new in
                withAnimation(.smooth) { if let i = model.config.keyboard.snippets.firstIndex(where: { $0.id == new.id }) { model.config.keyboard.snippets[i] = new } else { model.config.keyboard.snippets.append(new) } }
            }
        }
    }
}

extension KeyboardConfig {
    /// Something opens the list already.
    var opensSnippets: Bool { (shortcuts + layer + sequences).contains { $0.action == .system(.snippets) || $0.held == .system(.snippets) } || tapped == .system(.snippets) }
}

struct SnippetEditor: View {
    @Local var snippet: Snippet
    var done: (Snippet) -> Void
    @Environment(\.dismiss) private var dismiss
    init(snippet: Snippet, done: @escaping (Snippet) -> Void) { _snippet = Local(wrappedValue: snippet); self.done = done }
    var body: some View {
        SheetFrame(title: L("Snippet")) {
            InputField(prompt: L("Name, such as Address"), text: $snippet.name, symbol: "tag")
            NoteField(label: L("Text"), text: $snippet.text, height: 130)
            HStack(spacing: 8) {
                Text("Add").foregroundStyle(Color.secondaryText)
                ForEach(Snippet.Part.allCases, id: \.self) { p in Button(p.title) { snippet.text += p.mark }.buttonStyle(PillButtonStyle()) }
            }
            Text("Up to \(Typing.limit.formatted()) characters. Don't keep passwords here, because Scurry's settings file isn't encrypted.").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            HStack { Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { done(snippet); dismiss() }.buttonStyle(PillButtonStyle(prominent: true)).disabled(snippet.text.isEmpty || snippet.text.count > Typing.limit)
            }
        }
    }
}
extension Snippet.Part {
    var title: String { switch self { case .date: L("Date"); case .time: L("Time"); case .clipboard: L("Clipboard"); case .cursor: L("Cursor") } }
}
