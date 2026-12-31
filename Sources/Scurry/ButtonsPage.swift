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
        VStack(alignment: .leading, spacing: 28) {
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
            GestureMap(button: selected, profile: profile, onSelect: select)
        }
        .sheet(isPresented: $detecting) { DetectSheet { select($0) } }
    }

    private func select(_ n: Int) { withAnimation(.spring(duration: 0.4, bounce: 0.3)) { selected = n } }
    private func buttons(_ p: Profile) -> [Int] { Set([2, 3, 4, selected] + p.mappings.map(\.button)).sorted() }
}

/// The page's main control. The mouse sits in the middle and a strand of light runs to
/// each drag action, in the direction you would drag.
struct GestureMap: View {
    var button: Int
    @Binding var profile: Profile
    var onSelect: (Int) -> Void
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 28) {
            GeometryReader { g in
                let c = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
                let ends: [(Trigger, CGPoint)] = [
                    (.dragUp, CGPoint(x: c.x, y: 36)), (.dragDown, CGPoint(x: c.x, y: g.size.height - 36)),
                    (.dragLeft, CGPoint(x: 100, y: c.y)), (.dragRight, CGPoint(x: g.size.width - 100, y: c.y))]
                ZStack {
                    ForEach(ends, id: \.0) { t, end in
                        ForEach(0..<3, id: \.self) { i in
                            Tendril(end: end, bend: Double(i - 1) * 34)
                                .stroke(action(t).0 == nil ? .white.opacity(0.18) : Theme.accent.opacity(i == 1 ? 1 : 0.5),
                                        style: StrokeStyle(lineWidth: i == 1 ? 3 : 1.4, lineCap: .round, dash: action(t).0 == nil ? [3, 7] : []))
                        }
                    }
                    MouseArt(selected: button, onSelect: onSelect).scaleEffect(0.78).position(c)
                    ForEach(ends, id: \.0) { t, end in tile(t).frame(width: 196, height: 72).position(end) }
                }
            }.frame(height: 390)
            HStack(spacing: 18) { tile(.click); tile(.doubleClick); tile(.hold) }.frame(height: 72)
        }
    }

    /// The action in effect, and whether it comes from All apps.
    private func action(_ t: Trigger) -> (Action?, Bool) {
        func find(_ p: Profile) -> Action? { p.mappings.last { $0.button == button && $0.trigger == t }?.action }
        if let own = find(profile) { return (own, false) }
        let inherited = profile.bundleID == nil ? nil : find(model.config.defaultProfile)
        return (inherited, inherited != nil)
    }

    private func tile(_ t: Trigger) -> some View {
        let (current, inherited) = action(t)
        return ActionMenu(action: Binding(get: { inherited ? nil : current }, set: { set(t, $0) })) {
            GestureTile(trigger: t, action: current, isInherited: inherited)
        }
        .accessibilityLabel("\(buttonName(button)), \(t.title): \(current?.title ?? "not set")")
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
        let shape = Capsule()
        HStack(spacing: 11) {
            Image(systemName: action?.symbol ?? "plus").font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white).contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44).background(action == nil ? .white.opacity(0.12) : Theme.accent, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(action?.title ?? "Not set").contentTransition(.opacity).font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(isInherited ? "From All apps" : trigger.title).font(.system(size: 11)).foregroundStyle(Color.secondaryText).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).frame(maxWidth: .infinity, maxHeight: .infinity)
        // Opaque, so the strands end cleanly at its edge.
        .background { shape.fill(Theme.base); shape.fill(.white.opacity(action == nil ? 0.06 : 0.14)) }
        .overlay(shape.strokeBorder(.white.opacity(0.2)))
        .contentShape(shape).opacity(isInherited ? 0.8 : 1)
    }
}

/// A curved line of light from the centre of the map to one action.
struct Tendril: Shape {
    var end: CGPoint, bend: Double
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), dx = end.x - c.x, dy = end.y - c.y, l = max(hypot(dx, dy), 1)
        let nx = -dy / l * bend, ny = dx / l * bend
        return Path { p in
            p.move(to: c)
            p.addCurve(to: end, control1: CGPoint(x: c.x + dx * 0.45 + nx, y: c.y + dy * 0.45 + ny),
                       control2: CGPoint(x: c.x + dx * 0.7 - nx, y: c.y + dy * 0.7 - ny))
        }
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
            Text(title).font(.system(size: 20, weight: .bold))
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
            Text(combo?.label ?? "Waiting for keys…").font(.system(size: 26, weight: .semibold))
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
