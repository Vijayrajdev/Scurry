import AppKit
import ScurryCore
import SwiftUI

/// Notes that belong at the top of every keyboard page.
private struct KeyboardNotes: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var keyboards: KeyboardController
    var body: some View {
        if model.isPaused, model.config.keyboard.isOn { Notice(symbol: "pause.circle", title: L("Scurry is paused"), detail: L("Every key does what it did before. Resume Scurry to use your changes.")) }
        if keyboards.otherApps.contains(OtherApps.takesKeyboards) {
            Notice(symbol: "exclamationmark.triangle", title: L("Karabiner-Elements is running too"), detail: L("It takes hold of whole keyboards, so Scurry leaves their keys to it. Shortcuts still work."))
        } else if !keyboards.otherApps.isEmpty {
            Notice(symbol: "exclamationmark.triangle", title: L("Also running: \(keyboards.otherApps.formatted(.list(type: .and)))"), detail: L("If a key does two things, change it in only one app."))
        }
    }
}

/// What each key on a keyboard does.
struct KeysPage: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var keyboards: KeyboardController
    @StateObject private var bluetooth = BluetoothDetails()
    @Local var chosen: KeyboardID? = nil
    @Local var key: Key? = nil
    @Local var testing = false
    @Local var warnsPassword: KeySwap? = nil
    private var shown: ConnectedKeyboard? { keyboards.keyboards.first { $0.keyboard == chosen } ?? keyboards.keyboards.first }

    var body: some View {
        PageStack {
            PageHeader(title: L("Keyboard"), subtitle: L("Make any keyboard feel at home on your Mac. Scurry never sees what you type."))
            KeyboardNotes(keyboards: keyboards)
            if let k = shown {
                let s = model.config.keyboard[k.keyboard, k.name]
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 12) {
                        if keyboards.keyboards.count > 1 {
                            Picker("Keyboard", selection: Binding(get: { k.keyboard }, set: { chosen = $0; key = nil })) { ForEach(keyboards.keyboards) { Text($0.name).tag($0.keyboard) } }.labelsHidden().fixedSize().controlSize(.large).quiet()
                        } else { Text(k.name).face(.system(size: 15, weight: .semibold)) }
                        Text(about(k)).foregroundStyle(Color.secondaryText)
                        Spacer(minLength: 0)
                        Button("Test keys…") { testing = true }.buttonStyle(PillButtonStyle())
                    }
                    KeyboardPicture(keyboard: k.keyboard, swaps: model.config.keyboard.isOn ? s.all : [], selected: $key).frame(maxWidth: .infinity)
                    chooser(k, s)
                    if keyboards.refused.contains(k.keyboard) { Label("macOS didn't accept the changes on this keyboard. Unplug it and connect it again, or restart your Mac.", systemImage: "exclamationmark.triangle").fixedSize(horizontal: false, vertical: true) }
                    if keyboards.alsoChanged(k.keyboard) { Label("System Settings or another app also changes keys here. The two add up, so use only one.", systemImage: "info.circle").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
                }.card().disabled(!model.config.keyboard.isOn)
                VStack(alignment: .leading, spacing: 18) {
                    if !k.keyboard.isBuiltIn {
                        option(L("Swap Alt and the Windows key"), L("Command sits beside the space bar, as it does on a Mac keyboard."), setting(k, \.swapsAlt))
                        option(L("Use F1 to F12 as on a MacBook"), L("Brightness, Mission Control, Spotlight, playback and volume. F5 and F6 stay as they are. On Apple's own keyboards, use System Settings instead."), setting(k, \.mediaRow))
                    } else {
                        Text("This is your MacBook's own keyboard. Nothing changes on it unless you choose a key above.").foregroundStyle(Color.secondaryText)
                    }
                    LanguageRow(keyboard: k, keyboards: keyboards)
                }.toggleStyle(TrailingSwitchStyle()).card().disabled(!model.config.keyboard.isOn)
            } else {
                Notice(symbol: "keyboard", title: L("No keyboard is connected"), detail: L("Connect one and it appears here."))
            }
            Beside(alignment: .center, spacing: 14) {
                option(L("Change keyboards with Scurry"), L("Turn this off to leave every key and shortcut to macOS. Your mouse and displays aren't affected."), $model.config.keyboard.isOn).toggleStyle(TrailingSwitchStyle())
                Button("Put every key back") { key = nil; keyboards.reset() }.buttonStyle(PillButtonStyle()).disabled(model.config.keyboard.keyboards.isEmpty)
            }.card()
        }
        .onAppear { keyboards.look(); bluetooth.start(asking: false) }
        .onDisappear { bluetooth.stop() }
        .sheet(isPresented: $testing) { KeyTester(keyboards: keyboards) }
        .alert("Passwords use this key too", isPresented: Binding(get: { warnsPassword != nil }, set: { if !$0 { warnsPassword = nil } })) {
            Button("Change it") { if let s = warnsPassword, let k = shown { set(k, s.from, to: s.to) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("If your password has “\(warnsPassword?.from.name ?? "")” in it, remember that this keyboard types something else there, even on the lock screen. After a restart, the key is normal until you log in.") }
    }

    private func about(_ k: ConnectedKeyboard) -> String {
        [k.keyboard.isBuiltIn ? "" : k.isBluetooth ? L("Bluetooth") : k.connection, (bluetooth.details[k.name]?.battery ?? k.battery).map { "\($0)% battery" } ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    private func setting(_ k: ConnectedKeyboard, _ path: WritableKeyPath<KeyboardSettings, Bool>) -> Binding<Bool> {
        Binding(get: { model.config.keyboard[k.keyboard, k.name][keyPath: path] }, set: { v in change(k) { $0[keyPath: path] = v } })
    }
    private func change(_ k: ConnectedKeyboard, _ edit: (inout KeyboardSettings) -> Void) {
        withAnimation(.smooth(duration: 0.2)) { if let problem = keyboards.change(k, edit) { model.message = problem } }
    }
    private func set(_ k: ConnectedKeyboard, _ from: Key, to: Key?) {
        change(k) { s in
            s.swaps.removeAll { $0.from == from }
            // Choosing the key itself also undoes a wider change, such as the Alt swap.
            if let to { s.swaps.append(KeySwap(from, to)) }
        }
    }

    private func chooser(_ k: ConnectedKeyboard, _ s: KeyboardSettings) -> some View {
        HStack(spacing: 12) {
            if let key {
                let now = s.all.first { $0.from == key }?.to ?? key
                KeyCap(text: key.name)
                Text("acts as").foregroundStyle(Color.secondaryText)
                Menu(now == .spare ? L("the Scurry key") : now.name) {
                    ForEach(Key.groups, id: \.name) { g in Menu(g.name) { ForEach(g.keys, id: \.self) { t in Button(t.name) { pick(k, key, t) } } } }
                    Menu("Media and Mac keys") { ForEach(Key.media, id: \.self) { t in Button(t.name) { pick(k, key, t) } } }
                    Divider()
                    Button("Nothing") { pick(k, key, .nothing) }
                }.fixedSize().controlSize(.large).quiet().disabled(now == .spare)
                if now == .spare { Text("Change that on the Scurry key page.").foregroundStyle(Color.secondaryText) }
                else if s.swaps.contains(where: { $0.from == key }) { Button("Put it back") { set(k, key, to: nil) }.buttonStyle(PillButtonStyle()) }
            } else {
                Text("Click a key to change what it does.").foregroundStyle(Color.secondaryText)
            }
            Spacer(minLength: 0)
        }.frame(minHeight: 30)
    }
    private func pick(_ k: ConnectedKeyboard, _ from: Key, _ to: Key) {
        if KeySafety.changesPasswords([KeySwap(from, to)]) { warnsPassword = KeySwap(from, to) } else { set(k, from, to: to) }
    }
}

/// A keyboard you can click. Changed keys are magenta and show what they do now.
struct KeyboardPicture: View {
    var keyboard: KeyboardID, swaps: [KeySwap]
    @Binding var selected: Key?
    @Environment(\.uiScale) private var scale

    private struct Cap { var key: Key?, width: CGFloat = 1 }
    private static func row(_ keys: [UInt64]) -> [Cap] { keys.map { Cap(key: Key($0)) } }
    /// The main block is 15 units wide in every row.
    private static let top: [Cap] = [Cap(key: .escape, width: 1.5)] + (1...12).map { Cap(key: .f($0), width: 13.5 / 12) }
    private static let middle: [[Cap]] = [
        row([0x35] + Array(0x1E...0x27) + [0x2D, 0x2E]) + [Cap(key: .delete, width: 2)],
        [Cap(key: .tab, width: 1.5)] + row([20, 26, 8, 21, 23, 28, 24, 12, 18, 19, 0x2F, 0x30]) + [Cap(key: Key(0x31), width: 1.5)],
        [Cap(key: .capsLock, width: 1.75)] + row([4, 22, 7, 9, 10, 11, 13, 14, 15, 0x33, 0x34]) + [Cap(key: .returnKey, width: 2.25)],
        [Cap(key: .shift, width: 2.25)] + row([29, 27, 6, 25, 5, 17, 16, 0x36, 0x37, 0x38]) + [Cap(key: .rightShift, width: 2.75)],
    ]
    private static let pcBottom = [Cap(key: .control, width: 1.25), Cap(key: .command, width: 1.25), Cap(key: .option, width: 1.25), Cap(key: .space, width: 6.25), Cap(key: .rightOption, width: 1.25), Cap(key: .rightCommand, width: 1.25), Cap(key: .menu, width: 1.25), Cap(key: .rightControl, width: 1.25)]
    private static let macBottom = [Cap(key: nil), Cap(key: .control), Cap(key: .option), Cap(key: .command, width: 1.25), Cap(key: .space, width: 5.5), Cap(key: .rightCommand, width: 1.25), Cap(key: .rightOption), Cap(key: Key(0x50)), Cap(key: Key(0x52), width: 0.5), Cap(key: Key(0x51), width: 0.5), Cap(key: Key(0x4F))]
    private static let side: [[Key?]] = [[.printScreen, .scrollLock, .pause], [.insert, .home, .pageUp], [.forwardDelete, .end, .pageDown], [nil, nil, nil], [nil, Key(0x52), nil], [Key(0x50), Key(0x51), Key(0x4F)]]

    var body: some View {
        let isMac = keyboard.isBuiltIn || keyboard.vendor == 0x05AC || keyboard.vendor == 0x004C
        let map = Dictionary(swaps.map { ($0.from, $0.to) }, uniquingKeysWith: { $1 })
        let rows = [Self.top] + Self.middle + [isMac ? Self.macBottom : Self.pcBottom]
        let unit = (scale.isCompact ? (isMac ? 41.0 : 34.0) : isMac ? 46.0 : 42.0) * scale.layout, gap = 4.0 * scale.layout
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: gap) {
                ForEach(rows.indices, id: \.self) { r in
                    HStack(spacing: gap) {
                        ForEach(rows[r].indices, id: \.self) { i in cap(rows[r][i].key, unit * rows[r][i].width - gap, r == 0 ? unit * 0.7 : unit - gap, map, isMac) }
                        if !isMac {
                            Color.clear.frame(width: unit * 0.3, height: 1)
                            ForEach(0..<3, id: \.self) { i in
                                if let key = Self.side[r][i] { cap(key, unit - gap, r == 0 ? unit * 0.7 : unit - gap, map, isMac) } else { Color.clear.frame(width: unit - gap, height: 1) }
                            }
                        }
                    }
                }
            }
        }.scrollBounceBehavior(.basedOnSize, axes: .horizontal).scrollIndicators(.never).fixedSize(horizontal: !scale.isCompact, vertical: true)
    }

    @ViewBuilder private func cap(_ key: Key?, _ width: CGFloat, _ height: CGFloat, _ map: [Key: Key], _ isMac: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6 * scale.layout, style: .continuous), to = key.flatMap { map[$0] }, isOn = key != nil && selected == key
        if let key {
            Button { withAnimation(.smooth(duration: 0.15)) { selected = isOn ? nil : key } } label: {
                Text((to ?? key).short(isMac)).face(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 2)
                    .foregroundStyle(to == nil ? .ink : .white)
                    .frame(width: width, height: height)
                    .background(to == nil ? Theme.raised : Theme.fill, in: shape)
                    .overlay { if isOn { shape.strokeBorder(Theme.accent, lineWidth: 2) } }
                    .contentShape(shape)
            }
            .buttonStyle(.plain).help(to.map { L("\(key.name) acts as \($0 == .spare ? L("the Scurry key") : $0.name)") } ?? key.name)
            .accessibilityLabel(to.map { L("\(key.name), acts as \($0 == .spare ? L("the Scurry key") : $0.name)") } ?? key.name).accessibilityAddTraits(isOn ? .isSelected : [])
        } else {
            Text("fn").face(.system(size: 11, weight: .medium)).foregroundStyle(Color.secondaryText).frame(width: width, height: height).background(Theme.raised.opacity(0.5), in: shape).help("macOS keeps this key for itself")
        }
    }
}

extension Key {
    /// What fits on a key.
    func short(_ isMac: Bool) -> String {
        switch self {
        case .escape: "esc"
        case .tab: "tab"
        case .capsLock: "caps"
        case .returnKey: "return"
        case .delete: "delete"
        case .shift, .rightShift: "⇧"
        case .control, .rightControl: "⌃"
        case .option, .rightOption: isMac ? "⌥" : "⌥ Alt"
        case .command, .rightCommand: isMac ? "⌘" : "⌘ Win"
        case .space: ""
        case .forwardDelete: "del"
        case .insert: "ins"
        case .home: "home"
        case .end: "end"
        case .pageUp: "pgup"
        case .pageDown: "pgdn"
        case .printScreen: "prt"
        case .scrollLock: "scr"
        case .pause: "pse"
        case .menu: "menu"
        case .grave: "`"
        case .spare: "Scurry"
        case .nothing: "off"
        case .brightnessDown: "☀︎−"
        case .brightnessUp: "☀︎+"
        case .missionControl: "MC"
        case .spotlight: "find"
        case .previousTrack: "⏮︎"
        case .playPause: "⏯︎"
        case .nextTrack: "⏭︎"
        case .mute: "mute"
        case .volumeDown: "vol−"
        case .volumeUp: "vol+"
        case Key(0x50): "←"
        case Key(0x4F): "→"
        case Key(0x52): "↑"
        case Key(0x51): "↓"
        case Key(0x2D): "-"
        case Key(0x2E): "="
        default: name
        }
    }
}

/// Shows what a pressed key sends. It sees keys only while it's open and in front.
struct KeyTester: View {
    @ObservedObject var keyboards: KeyboardController
    @Environment(\.dismiss) private var dismiss
    @Local var monitor: Any? = nil
    @Local var key = L("Press any key")
    @Local var detail = L("You'll see what your Mac gets, after any changes.")
    var body: some View {
        SheetFrame(title: L("Test keys")) {
            VStack(spacing: 6) {
                Text(key).face(.system(size: 26, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.5)
                Text(detail).foregroundStyle(Color.secondaryText)
            }.frame(maxWidth: .infinity).padding(.vertical, 28).background(Theme.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("Nothing is kept, and Scurry stops looking when you close this.").face(.callout).foregroundStyle(Color.secondaryText)
            HStack { Spacer(); Button("Done") { dismiss() }.buttonStyle(PillButtonStyle(prominent: true)) }
        }
        .onAppear {
            keyboards.recorder(isOpen: true)
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged, .systemDefined]) { e in
                switch e.type {
                case .keyDown:
                    guard !e.isARepeat else { return nil }
                    show(Key.at(e.keyCode)?.name ?? KeyCombo(event: e).label, e.keyCode, e)
                case .flagsChanged:
                    // Only when it goes down.
                    guard let k = Key.at(e.keyCode), !e.modifierFlags.intersection([.shift, .control, .option, .command, .capsLock]).isEmpty else { return e }
                    show(k.name, e.keyCode, e)
                default:
                    guard e.subtype.rawValue == 8, (e.data1 >> 8) & 0xFF == 0xA else { return e }
                    key = L("A media key"); detail = L("Brightness, volume or playback, number \((e.data1 >> 16) & 0xFFFF)")
                    return e
                }
                return nil
            }
        }
        .onDisappear { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil; keyboards.recorder(isOpen: false) }
    }
    private func show(_ name: String, _ code: UInt16, _ e: NSEvent) {
        key = name
        let held = ModifierKey.allCases.filter { ModifierSet(flags: UInt64(e.modifierFlags.rawValue)).contains($0.set) }.map(\.title)
        detail = L("Mac key code \(code)") + (held.isEmpty ? "" : ", with \(held.formatted(.list(type: .and)))")
    }
}

/// The layout or language macOS types with while this keyboard is connected.
private struct LanguageRow: View {
    var keyboard: ConnectedKeyboard
    @ObservedObject var keyboards: KeyboardController
    @EnvironmentObject var model: AppModel
    @Local var all: [InputSources.Source] = []
    var body: some View {
        let now = model.config.keyboard[keyboard.keyboard, keyboard.name].inputSource
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Type with")
                Text("Scurry switches to this layout or language when the keyboard connects, and back when it's gone.").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }.accessibilityHidden(true)
            Spacer(minLength: 12)
            Picker("Type with", selection: Binding(get: { now }, set: { keyboards.setInputSource($0, keyboard) })) {
                Text("No change").tag(String?.none)
                ForEach(all) { Text($0.name).tag(String?.some($0.id)) }
                if let now, !all.contains(where: { $0.id == now }) { Text("Not on this Mac").tag(String?.some(now)) }
            }.labelsHidden().fixedSize().quiet()
        }.onAppear { all = InputSources.all() }
    }
}

/// "Keep these keys?", which answers no by itself.
struct KeyCheck: ViewModifier {
    @ObservedObject var keyboards: KeyboardController
    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { keyboards.check != nil }, set: { _ in })) {
            SheetFrame(title: L("Keep these keys?")) {
                Text("Try typing. If something is wrong, do nothing, and the keys go back in \(keyboards.check?.seconds ?? 0) s.")
                    .monospacedDigit().foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                KeyTry()
                HStack { Spacer()
                    Button("Go back") { keyboards.answer(keep: false) }.buttonStyle(PillButtonStyle())
                    Button("Keep") { keyboards.answer(keep: true) }.buttonStyle(PillButtonStyle(prominent: true))
                }
            }.interactiveDismissDisabled()
        }
    }
}
private struct KeyTry: View {
    @Local var text = ""
    var body: some View { InputField(prompt: L("Type here to try"), text: $text, symbol: "keyboard") }
}

/// Keys and combinations that do something anywhere.
struct ShortcutsPage: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var keyboards: KeyboardController
    @Local var editing: KeyShortcut? = nil
    private var config: Binding<KeyboardConfig> { $model.config.keyboard }

    var body: some View {
        let c = model.config.keyboard, hasWindows = KeyboardConfig.windowSet.allSatisfy { w in c.shortcuts.contains { $0.combo.plain == w.combo.plain && $0.bundleID == nil } }
        PageStack {
            PageHeader(title: L("Shortcuts"), subtitle: L("Press a key or a combination to do anything Scurry can."))
            KeyboardNotes(keyboards: keyboards)
            if !model.hasPermission { Notice(symbol: "hand.raised", title: L("Shortcuts need Accessibility permission"), detail: L("Allow it on the Home page. Changed keys work without it.")) }
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Text("Your shortcuts").face(.system(size: 15, weight: .semibold))
                    Spacer()
                    Button(hasWindows ? "Window shortcuts added" : "Add window shortcuts") {
                        withAnimation(.smooth) { for w in KeyboardConfig.windowSet where !c.shortcuts.contains(where: { $0.combo.plain == w.combo.plain && $0.bundleID == nil }) { var w = w; w.id = UUID(); config.wrappedValue.shortcuts.append(w) } }
                    }.buttonStyle(PillButtonStyle()).disabled(hasWindows).help("⌃⌥ with the arrow keys, and U, I, J, K for the corners")
                    Button("Add a shortcut…") { editing = KeyShortcut(KeyCombo(keyCode: .max, modifiers: 0, label: ""), .system(.missionControl)) }.buttonStyle(PillButtonStyle(prominent: true)).disabled(c.shortcuts.count >= KeyboardConfig.limit)
                }
                if c.shortcuts.isEmpty {
                    Text("None yet. Open an app, snap a window, run a macro, or give Print Screen a job.").foregroundStyle(Color.secondaryText)
                }
                VStack(spacing: 0) { ForEach(c.shortcuts) { s in
                    row(s)
                    if s.id != c.shortcuts.last?.id { Divider() }
                } }
            }.card()
            SequencesCard(keyboards: keyboards)
            VStack(alignment: .leading, spacing: 18) {
                Text("From Windows, and for safety").face(.system(size: 15, weight: .semibold))
                option(L("Home and End move along the line"), L("To the start and the end of it, as in Windows. Terminals and remote desktops keep their own."), config.lineKeys)
                option(L("Hold ⌘Q to quit"), L("A quick press does nothing, so a slip can't close your work. Hold it for a second."), config.holdToQuit)
            }.toggleStyle(TrailingSwitchStyle()).card()
            LinksCard()
            Text("macOS tells Scurry only when one of these shortcuts is pressed. It doesn't pass on anything else you type.").face(.callout).foregroundStyle(Color.secondaryText)
        }
        .disabled(!c.isOn)
        .sheet(item: $editing) { s in
            ShortcutEditor(shortcut: s, keyboards: keyboards) { new in
                withAnimation(.smooth) { if let i = model.config.keyboard.shortcuts.firstIndex(where: { $0.id == new.id }) { model.config.keyboard.shortcuts[i] = new } else { model.config.keyboard.shortcuts.append(new) } }
            }
        }
    }

    private func row(_ s: KeyShortcut) -> some View {
        HStack(spacing: 12) {
            KeyCap(text: s.combo.label).frame(width: 120, alignment: .leading)
            Image(systemName: s.action.symbol).face(.system(size: 13, weight: .medium)).sized(width: 20).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.action.title).lineLimit(1)
                if let h = s.held { Text("Held: \(h.title)").face(.callout).foregroundStyle(Color.secondaryText).lineLimit(1) }
                if let id = s.bundleID { Text("Only in \(appName(Opener.app("", id)?.path ?? id))").face(.callout).foregroundStyle(Color.secondaryText) }
                if keyboards.unavailable.contains(s.id) { Text("Something else already uses this").face(.callout).foregroundStyle(Color.secondaryText) }
            }
            Spacer(minLength: 0)
            Button("Edit…") { editing = s }.quiet().accessibilityLabel("Edit \(s.combo.label)")
            Button("Remove \(s.combo.label)", systemImage: "minus.circle") { withAnimation(.smooth) { model.config.keyboard.shortcuts.removeAll { $0.id == s.id } } }.labelStyle(.iconOnly).buttonStyle(.plain)
        }.padding(.vertical, 8)
    }
}

/// Records the keys for a shortcut, and what it does.
struct ShortcutEditor: View {
    @EnvironmentObject var model: AppModel
    @Local var shortcut: KeyShortcut
    /// In the Scurry key's layer a single key is enough, and modifiers don't count.
    var isLayer = false
    /// The second of two presses.
    var isSecond = false
    @ObservedObject var keyboards: KeyboardController
    var done: (KeyShortcut) -> Void
    @Local var monitor: Any? = nil
    @Local var recording = true
    @Local var system: Set<KeyStroke> = []
    @Environment(\.dismiss) private var dismiss
    init(shortcut: KeyShortcut, isLayer: Bool = false, isSecond: Bool = false, keyboards: KeyboardController, done: @escaping (KeyShortcut) -> Void) {
        _shortcut = Local(wrappedValue: shortcut); self.isLayer = isLayer || isSecond; self.isSecond = isSecond; self.keyboards = keyboards; self.done = done
        _recording = Local(wrappedValue: shortcut.combo.keyCode == .max)
    }

    var body: some View {
        let isSet = shortcut.combo.keyCode != .max
        SheetFrame(title: isSecond ? L("After the first press") : isLayer ? L("With the Scurry key held") : L("Shortcut")) {
            Button { recording = true } label: {
                Text(recording ? (isLayer ? L("Press a key") : L("Press the keys")) : shortcut.combo.label).face(.system(size: 24, weight: .semibold)).foregroundStyle(recording ? Color.secondaryText : .ink)
                    .frame(maxWidth: .infinity).sized(height: 76).background(Theme.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay { if recording { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2) } }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("Click to record different keys")
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").fixedSize(horizontal: false, vertical: true) }
            else if isSet, !isLayer, system.contains(shortcut.combo.plain) { Label("macOS uses this for something. Scurry may not get it until you turn that off in System Settings.", systemImage: "info.circle").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
            LabeledContent("Does") {
                ActionMenu(action: Binding(get: { shortcut.action }, set: { shortcut.action = $0 ?? .disabled })) { Label(shortcut.action.title, systemImage: shortcut.action.symbol).lineLimit(1).frame(maxWidth: 240).padding(.horizontal, 12).sized(height: 30).background(Theme.raised, in: Capsule()) }
            }
            if !isSecond {
                LabeledContent("When held") {
                    ActionMenu(action: Binding(get: { shortcut.held }, set: { shortcut.held = $0 == .disabled ? nil : $0 })) { Label(shortcut.held?.title ?? L("The same"), systemImage: shortcut.held?.symbol ?? "equal").lineLimit(1).frame(maxWidth: 240).padding(.horizontal, 12).sized(height: 30).background(Theme.raised, in: Capsule()) }
                }
                if shortcut.held != nil { Text("Hold for 0.4 seconds. The first action then waits until you let go, and doesn't repeat.").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
            }
            if !isLayer {
                LabeledContent("In") {
                    Menu(shortcut.bundleID.map { appName(Opener.app("", $0)?.path ?? $0) } ?? "Every app") {
                        Button("Every app") { shortcut.bundleID = nil }
                        ForEach(model.config.appProfiles) { p in if let id = p.bundleID { Button(p.name) { shortcut.bundleID = id } } }
                        Divider()
                        Button("Choose an app…") { if let url = chooseApp(), let id = Bundle(url: url)?.bundleIdentifier { shortcut.bundleID = id } }
                    }.fixedSize().quiet()
                }
            }
            if case .openApp = shortcut.action { Text("Press it again to hide the app.").face(.callout).foregroundStyle(Color.secondaryText) }
            HStack { Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(PillButtonStyle())
                Button("Save") { done(shortcut); dismiss() }.buttonStyle(PillButtonStyle(prominent: true)).disabled(!isSet || problem != nil || shortcut.action == .disabled)
            }
        }
        .onAppear {
            keyboards.recorder(isOpen: true); system = Hotkeys.system()
            // Sees keys only while this is open and Scurry is in front.
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                guard recording else { return e }
                var c = KeyCombo(event: e)
                if let k = Key.at(e.keyCode), isLayer || Self.named.contains(e.keyCode) { c.label = String(c.label.prefix { "⌃⌥⇧⌘".contains($0) }) + k.name }
                if isLayer { c.label = Key.at(e.keyCode)?.name ?? c.label; c.modifiers = 0 }
                shortcut.combo = c; recording = false
                return nil
            }
        }
        .onDisappear { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil; keyboards.recorder(isOpen: false) }
    }
    /// Keys on a PC keyboard that a Mac knows by other names.
    private static let named: Set<UInt16> = [105, 107, 113, 114, 110]

    private var problem: String? {
        guard shortcut.combo.keyCode != .max else { return nil }
        if isSecond { return shortcut.combo.keyCode == 53 ? L("Escape cancels, so it can't be one of these.") : model.config.keyboard.sequences.contains { $0.id != shortcut.id && $0.combo.keyCode == shortcut.combo.keyCode } ? L("This key already has a job.") : nil }
        if isLayer { return model.config.keyboard.layer.contains { $0.id != shortcut.id && $0.combo.keyCode == shortcut.combo.keyCode } ? L("This key already has a job.") : nil }
        switch model.config.keyboard.conflict(shortcut) {
        case .needsModifier: return L("Hold ⌘, ⌃ or ⌥ as well, or this key couldn't type any more.")
        case .taken: return L("You already have a shortcut with these keys.")
        case .pressesItself: return L("This action presses the same keys, so it would set itself off again.")
        case nil: return nil
        }
    }
}

/// For Apple's Shortcuts app: links that control displays.
private struct LinksCard: View {
    @EnvironmentObject var model: AppModel
    @Local var showsAll = false
    private static let examples: [(LocalizedStringKey, String)] = [
        ("Set the brightness of the display under the pointer", "scurry://brightness?level=40"), ("Change one display, by name", "scurry://brightness?level=+10&display=NAME"), ("Every monitor at once", "scurry://brightness?level=70&display=all"),
        ("Contrast and volume", "scurry://volume?level=30"), ("Use a preset", "scurry://preset?name=Evening"), ("Switch the input (asks first)", "scurry://input?to=HDMI1"),
        ("Follow the MacBook, or stop", "scurry://follow?on=1"), ("Black out, or bring back", "scurry://blackout"), ("Face light", "scurry://facelight"), ("Pause or resume Scurry", "scurry://pause"),
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            option(L("Let Apple's Shortcuts control Scurry"), L("Add an Open URLs action with one of these links, for a Focus, a time or Siri. Websites can open links too, so there are none that could lose your work."), $model.allowsLinks).toggleStyle(TrailingSwitchStyle())
            DisclosureGroup("Links you can use", isExpanded: $showsAll) {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(Self.examples, id: \.1) { e in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 1) { Text(e.0); Text(e.1).face(.callout.mono()).foregroundStyle(Color.secondaryText).textSelection(.enabled) }
                            Spacer(minLength: 8)
                            Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(e.1, forType: .string) }.quiet().accessibilityLabel("Copy \(e.1)")
                        }
                    }
                }.padding(.top, 10)
            }
        }.card()
    }
}

/// Shortcuts of two presses: one to start, and one to choose.
private struct SequencesCard: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var keyboards: KeyboardController
    @Local var editing: KeyShortcut? = nil
    @Local var picksStarter = false
    var body: some View {
        let c = model.config.keyboard
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text("Two presses").face(.system(size: 15, weight: .semibold))
                Spacer()
                Button(c.starter.map { "First: \($0.label)" } ?? "Choose the first press…") { picksStarter = true }.buttonStyle(PillButtonStyle())
                Button("Add a second…") { editing = KeyShortcut(KeyCombo(keyCode: .max, modifiers: 0, label: ""), .system(.missionControl)) }.buttonStyle(PillButtonStyle(prominent: true)).disabled(c.starter == nil || c.sequences.count >= KeyboardConfig.limit)
            }
            Text("Press a combination such as ⌃Space, then one key. Scurry shows the choices, and waits a second and a half.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            if let s = c.starter, !s.canBeShortcut { Label("Hold ⌘, ⌃ or ⌥ for the first press.", systemImage: "exclamationmark.triangle") }
            else if let s = c.starter, Hotkeys.system().contains(s.plain) { Label("macOS uses \(s.label) for something. Turn that off in System Settings > Keyboard > Keyboard Shortcuts, or choose another.", systemImage: "info.circle").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
            VStack(spacing: 0) { ForEach(c.sequences) { s in
                Divider()
                HStack(spacing: 12) {
                    HStack(spacing: 6) { KeyCap(text: c.starter?.label ?? "…"); KeyCap(text: s.combo.label) }.frame(width: 170, alignment: .leading)
                    Image(systemName: s.action.symbol).face(.system(size: 13, weight: .medium)).sized(width: 20).accessibilityHidden(true)
                    Text(s.action.title).lineLimit(1)
                    Spacer(minLength: 0)
                    Button("Edit…") { editing = s }.quiet().accessibilityLabel("Edit \(s.combo.label)")
                    Button("Remove \(s.combo.label)", systemImage: "minus.circle") { withAnimation(.smooth) { model.config.keyboard.sequences.removeAll { $0.id == s.id } } }.labelStyle(.iconOnly).buttonStyle(.plain)
                }.padding(.vertical, 8)
            } }
        }.card()
        .sheet(item: $editing) { s in
            ShortcutEditor(shortcut: s, isSecond: true, keyboards: keyboards) { new in
                withAnimation(.smooth) { if let i = model.config.keyboard.sequences.firstIndex(where: { $0.id == new.id }) { model.config.keyboard.sequences[i] = new } else { model.config.keyboard.sequences.append(new) } }
            }
        }
        .sheet(isPresented: $picksStarter) { KeySheet { model.config.keyboard.starter = $0 }.onAppear { keyboards.recorder(isOpen: true) }.onDisappear { keyboards.recorder(isOpen: false) } }
    }
}

/// One key that gives the others a second job while it's held.
struct ScurryKeyPage: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var keyboards: KeyboardController
    @Local var editing: KeyShortcut? = nil
    var body: some View {
        let c = model.config.keyboard
        PageStack {
            PageHeader(title: L("Scurry key"), subtitle: L("Hold one key, and the others get a second job."))
            KeyboardNotes(keyboards: keyboards)
            VStack(alignment: .leading, spacing: 18) {
                Text("Which key").face(.system(size: 15, weight: .semibold))
                ForEach(keyboards.keyboards) { k in
                    HStack {
                        Text(k.name)
                        Spacer(minLength: 12)
                        Picker("Scurry key on \(k.name)", selection: Binding(get: { c[k.keyboard, k.name].layerKey }, set: { v in withAnimation(.smooth) { if let p = keyboards.change(k, { $0.layerKey = v }) { model.message = p } } })) {
                            Text("None").tag(Key?.none)
                            ForEach(KeyboardSettings.layerKeys.filter { !k.keyboard.isBuiltIn || ![Key.menu, .insert, .rightControl].contains($0) }, id: \.self) { Text($0.name).tag(Key?.some($0)) }
                        }.labelsHidden().fixedSize().quiet()
                    }
                }
                Text("Caps Lock is a good choice, because it's easy to reach and rarely used. It stops being Caps Lock on that keyboard.").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }.card()
            Group {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("While you hold it").face(.system(size: 15, weight: .semibold))
                        Spacer()
                        Button("Add a key…") { editing = KeyShortcut(KeyCombo(keyCode: .max, modifiers: 0, label: ""), .system(.missionControl)) }.buttonStyle(PillButtonStyle(prominent: true)).disabled(c.layer.count >= KeyboardConfig.limit)
                    }
                    option(L("H, J, K and L are arrow keys"), L("Left, down, up and right, without moving your hand. ⇧, ⌥ and ⌘ work with them too."), $model.config.keyboard.layerArrows).toggleStyle(TrailingSwitchStyle())
                    VStack(spacing: 0) { ForEach(c.layer) { s in
                        Divider()
                        HStack(spacing: 12) {
                            KeyCap(text: s.combo.label).frame(width: 120, alignment: .leading)
                            Image(systemName: s.action.symbol).face(.system(size: 13, weight: .medium)).sized(width: 20).accessibilityHidden(true)
                            Text(s.action.title).lineLimit(1)
                            Spacer(minLength: 0)
                            Button("Edit…") { editing = s }.quiet().accessibilityLabel("Edit \(s.combo.label)")
                            Button("Remove \(s.combo.label)", systemImage: "minus.circle") { withAnimation(.smooth) { model.config.keyboard.layer.removeAll { $0.id == s.id } } }.labelStyle(.iconOnly).buttonStyle(.plain)
                        }.padding(.vertical, 8)
                    } }
                }.card()
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("When you only tap it")
                        Text("A quick press by itself, without another key.").face(.callout).foregroundStyle(Color.secondaryText)
                    }
                    Spacer(minLength: 12)
                    TapMenu(action: $model.config.keyboard.tapped)
                }.card()
                option(L("Show a guide when you hold it"), L("Hold the key still for a moment to see everything it can do."), $model.config.keyboard.showsGuide).toggleStyle(TrailingSwitchStyle()).card()
            }.disabled(!c.usesLayer)
        }
        .disabled(!c.isOn)
        .onAppear { keyboards.look() }
        .sheet(item: $editing) { s in
            ShortcutEditor(shortcut: s, isLayer: true, keyboards: keyboards) { new in
                withAnimation(.smooth) { if let i = model.config.keyboard.layer.firstIndex(where: { $0.id == new.id }) { model.config.keyboard.layer[i] = new } else { model.config.keyboard.layer.append(new) } }
            }
        }
    }
}

/// What a tap does: the usual three, or anything else.
private struct TapMenu: View {
    @Binding var action: Action?
    private static let escape = Action.key(KeyCombo(keyCode: 53, modifiers: 0, label: "Escape")), caps = Action.key(KeyCombo(keyCode: 57, modifiers: 0, label: "Caps Lock"))
    var body: some View {
        HStack(spacing: 10) {
            Picker("When you only tap it", selection: Binding(get: { action }, set: { action = $0 })) {
                Text("Nothing").tag(Action?.none)
                Text("Escape").tag(Action?.some(Self.escape))
                Text("Caps Lock").tag(Action?.some(Self.caps))
                if let action, action != Self.escape, action != Self.caps { Text(action.title).tag(Action?.some(action)) }
            }.labelsHidden().fixedSize().quiet()
            ActionMenu(action: Binding(get: { action }, set: { action = $0 == .disabled ? nil : $0 })) { Text("Other…").pillLabel().background(Theme.raised, in: Capsule()) }
        }
    }
}
