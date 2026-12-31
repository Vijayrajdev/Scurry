import AppKit
import ScurryCore
import SwiftUI

struct ButtonsPage: View {
    @EnvironmentObject var model: AppModel
    @Binding var profileID: UUID?
    @Binding var selected: Int
    @Local var detecting = false
    @Namespace private var chip

    var body: some View {
        let profile = model.profile(profileID)
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Buttons", subtitle: profile.wrappedValue.bundleID == nil
                ? "Pick a button, then choose what each gesture does. Left and right click never change."
                : "These replace the All apps settings while \(profile.wrappedValue.name) is in front.")
            HStack(spacing: 8) {
                ForEach(buttons(profile.wrappedValue), id: \.self) { n in
                    Button { select(n) } label: {
                        Text(buttonName(n)).font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background {
                                if selected == n { Capsule().fill(Theme.accent).matchedGeometryEffect(id: "chip", in: chip) }
                                else { Capsule().fill(.white.opacity(0.09)) }
                            }.contentShape(Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected == n ? .isSelected : [])
                }
                Button("Find a button", systemImage: "dot.radiowaves.left.and.right") { detecting = true }.buttonStyle(PillButtonStyle())
                Spacer(minLength: 0)
                ProfilePicker(profileID: $profileID)
            }
            HStack(alignment: .center, spacing: 22) {
                MouseArt(selected: selected, onSelect: select)
                GesturePad(button: selected, profile: profile)
            }.card()
        }
        .sheet(isPresented: $detecting) { DetectSheet { select($0) } }
    }

    private func select(_ n: Int) { withAnimation(.spring(duration: 0.4, bounce: 0.3)) { selected = n } }
    private func buttons(_ p: Profile) -> [Int] { Set([2, 3, 4, selected] + p.mappings.map(\.button)).sorted() }
}

/// The page's main control: each tile sits in the direction you drag, with click in the middle.
struct GesturePad: View {
    var button: Int
    @Binding var profile: Profile
    @EnvironmentObject var model: AppModel

    var body: some View {
        Group {
            VStack(spacing: 10) {
                HStack(spacing: 10) { Color.clear; tile(.dragUp); Color.clear }.frame(height: 88)
                HStack(spacing: 10) { tile(.dragLeft); tile(.click); tile(.dragRight) }.frame(height: 88)
                HStack(spacing: 10) { tile(.doubleClick); tile(.dragDown); tile(.hold) }.frame(height: 88)
            }
        }
    }

    private func tile(_ t: Trigger) -> some View {
        let own = profile.mappings.last { $0.button == button && $0.trigger == t }?.action
        let inherited = profile.bundleID == nil ? nil : model.config.defaultProfile.mappings.last { $0.button == button && $0.trigger == t }?.action
        return ActionMenu(action: Binding(get: { own }, set: { set(t, $0) })) {
            GestureTile(trigger: t, action: own ?? inherited, isInherited: own == nil && inherited != nil)
        }
        .accessibilityLabel("\(buttonName(button)), \(t.title): \((own ?? inherited)?.title ?? "not set")")
    }

    private func set(_ t: Trigger, _ action: Action?) {
        withAnimation(.smooth(duration: 0.3)) {
            profile.mappings.removeAll { $0.button == button && $0.trigger == t }
            if let action { profile.mappings.append(Mapping(button: button, trigger: t, action: action)) }
        }
    }
}

struct GestureTile: View {
    var trigger: Trigger, action: Action?, isInherited: Bool
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 5) {
            Image(systemName: action?.symbol ?? "plus").font(.system(size: 18, weight: .semibold))
                .foregroundStyle(action == nil ? Color.secondaryText : Theme.accent).contentTransition(.symbolEffect(.replace)).frame(height: 22)
            Text(action?.title ?? "Not set").font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            Label(isInherited ? "From All apps" : trigger.title, systemImage: trigger.symbol).font(.system(size: 11)).foregroundStyle(Color.secondaryText).lineLimit(1)
        }
        .padding(.horizontal, 6).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface.opacity(action == nil ? 0.06 : trigger == .click ? 0.50 : 0.28), in: shape)
        .overlay(shape.strokeBorder(.white.opacity(action == nil ? 0.22 : 0.16), style: StrokeStyle(lineWidth: 1, dash: action == nil ? [5, 4] : [])))
        .contentShape(shape).opacity(isInherited ? 0.7 : 1)
    }
}

/// A menu of every action. nil means "not set".
struct ActionMenu<Content: View>: View {
    @Binding var action: Action?
    var allowsMacro = true
    @ViewBuilder var label: Content
    @Local var editor: ActionEditor? = nil

    var body: some View {
        Menu {
            if let current = editorForCurrent { Button("Edit…", systemImage: "pencil") { editor = current }; Divider() }
            ForEach(SystemAction.groups, id: \.0) { group in
                Menu(group.0) { ForEach(group.1, id: \.self) { a in item(.system(a)) } }
            }
            Menu("Window") { ForEach(SnapPosition.allCases, id: \.self) { p in
                Button(p.title, systemImage: p.symbol) { action = .snap(p) }
            } }
            Divider()
            Button("Keyboard shortcut…", systemImage: "keyboard") { editor = .key }
            Button("Open an app…", systemImage: "app.badge") { if let url = chooseApp() { action = .openApp(path: url.path) } }
            Button("Run an Apple Shortcut…", systemImage: "square.2.layers.3d") { editor = .shortcut }
            if allowsMacro { Button("Macro…", systemImage: "list.number") { editor = .macro } }
            Divider()
            item(.disabled)
            if allowsMacro, action != nil { Button("Clear", systemImage: "xmark") { action = nil } }
        } label: { label }
        .menuStyle(.button).buttonStyle(TileButtonStyle()).menuIndicator(.hidden)
        .sheet(item: $editor) { e in
            switch e {
            case .key: KeySheet { action = .key($0) }
            case .shortcut: ShortcutSheet(name: { if case .shortcut(let n) = action { n } else { "" } }()) { action = .shortcut(name: $0) }
            case .macro: MacroSheet(steps: { if case .macro(let s) = action { s } else { [] } }()) { action = .macro($0) }
            }
        }
    }
    private func item(_ a: Action) -> some View { Button(a.title, systemImage: a.symbol) { action = a } }
    private var editorForCurrent: ActionEditor? {
        switch action {
        case .key: .key
        case .shortcut: .shortcut
        case .macro: .macro
        default: nil
        }
    }
}

enum ActionEditor: String, Identifiable { case key, shortcut, macro; var id: Self { self } }

struct SheetFrame<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.system(size: 20, weight: .bold, design: .rounded))
            content
        }
        .padding(24).frame(width: 460).foregroundStyle(.white).tint(Theme.accent).background(Theme.base)
    }
}

struct DetectSheet: View {
    var done: (Int) -> Void
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Local var monitor: Any? = nil

    var body: some View {
        SheetFrame(title: "Press a button on your mouse") {
            HStack { Spacer()
                Image(systemName: "computermouse.fill").font(.system(size: 52)).symbolEffect(.pulse)
                    .frame(width: 120, height: 120).glass(Circle(), tint: Theme.surface.opacity(0.4))
                Spacer() }
            Text("Point at this window and press any button except left or right click. You can also pick one:").foregroundStyle(Color.secondaryText)
            HStack {
                Menu("Choose a button") { ForEach(2..<10, id: \.self) { n in Button(buttonName(n)) { finish(n) } } }.fixedSize()
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .onAppear {
            // The engine sees the press while it is running; the window monitor covers the rest.
            model.engine.captureNextButton { n in Task { @MainActor in finish(n) } }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .otherMouseDown) { e in finish(e.buttonNumber); return nil }
        }
        .onDisappear {
            model.engine.captureNextButton(nil)
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
    private func finish(_ n: Int) { guard n >= 2 else { return }; done(n); dismiss() }
}

struct KeySheet: View {
    var done: (KeyCombo) -> Void
    @Environment(\.dismiss) private var dismiss
    @Local var monitor: Any? = nil
    @Local var combo: KeyCombo? = nil

    var body: some View {
        SheetFrame(title: "Press a keyboard shortcut") {
            Text(combo?.label ?? "Waiting for keys…").font(.system(size: 26, weight: .semibold, design: .rounded))
                .frame(maxWidth: .infinity).padding(.vertical, 22).glass(RoundedRectangle(cornerRadius: 16))
            HStack { Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") { if let combo { done(combo) }; dismiss() }.disabled(combo == nil) }
        }
        // Local monitor: sees keys only while this sheet is open and Scurry is in front.
        .onAppear { monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { combo = KeyCombo(event: $0); return nil } }
        .onDisappear { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
    }
}

extension KeyCombo {
    init(event: NSEvent) {
        let names: [UInt16: String] = [36: "Return", 48: "Tab", 49: "Space", 51: "Delete", 53: "Esc", 117: "Forward Delete",
            123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"]
        let parts: [(NSEvent.ModifierFlags, CGEventFlags, String)] = [
            (.control, .maskControl, "⌃"), (.option, .maskAlternate, "⌥"), (.shift, .maskShift, "⇧"), (.command, .maskCommand, "⌘")]
        var flags = CGEventFlags(), label = ""
        for (ns, cg, symbol) in parts where event.modifierFlags.contains(ns) { flags.insert(cg); label += symbol }
        let key = names[event.keyCode] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? "Key \(event.keyCode)"
        self.init(keyCode: event.keyCode, modifiers: flags.rawValue, label: label + key)
    }
}

struct ShortcutSheet: View {
    @Local var name: String
    var done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    init(name: String, done: @escaping (String) -> Void) { _name = Local(wrappedValue: name); self.done = done }
    var body: some View {
        SheetFrame(title: "Run an Apple Shortcut") {
            TextField("Name exactly as shown in the Shortcuts app", text: $name).textFieldStyle(.roundedBorder)
            HStack { Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { done(name.trimmingCharacters(in: .whitespaces)); dismiss() }.keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || name.hasPrefix("-")) }
        }
    }
}

struct MacroSheet: View {
    @Local var steps: [MacroStep]
    var done: ([MacroStep]) -> Void
    @Environment(\.dismiss) private var dismiss
    init(steps: [MacroStep], done: @escaping ([MacroStep]) -> Void) { _steps = Local(wrappedValue: steps); self.done = done }
    var body: some View {
        SheetFrame(title: "Macro") {
            Text("Steps run from top to bottom. Pausing Scurry stops a running macro.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach($steps) { $step in
                        HStack {
                            ActionMenu(action: Binding(get: { step.action }, set: { step.action = $0 ?? .disabled }), allowsMacro: false) {
                                Label(step.action.title, systemImage: step.action.symbol).lineLimit(1).padding(.vertical, 4)
                            }
                            Spacer(minLength: 0)
                            Stepper("wait \(step.delayMs) ms", value: $step.delayMs, in: 0...10_000, step: 50).font(.caption).fixedSize()
                            Button("Remove step", systemImage: "minus.circle.fill") {
                                let id = step.id
                                withAnimation(.smooth) { steps.removeAll { $0.id == id } }
                            }.labelStyle(.iconOnly).buttonStyle(.plain)
                        }
                    }
                }
            }.frame(height: 220)
            HStack {
                Button("Add step", systemImage: "plus") { withAnimation(.smooth) { steps.append(MacroStep(action: .system(.copy))) } }.disabled(steps.count >= 50)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { done(steps); dismiss() }.keyboardShortcut(.defaultAction).disabled(steps.isEmpty)
            }
        }
    }
}
