import AppKit
import ScurryCore
import SwiftUI

struct ButtonsPage: View {
    @EnvironmentObject var model: AppModel
    @Binding var profileID: UUID?
    @Binding var selected: Int
    @Local var detecting = false
    @Local var showsMore = false
    @Local var key: ModifierKey? = nil
    private var held: ModifierSet { key?.set ?? [] }
    @Namespace private var chip
    @Namespace private var chosen
    @Environment(\.uiScale) private var scale

    var body: some View {
        let profile = model.profile(profileID)
        let isDefault = profile.wrappedValue.isBase
        let actions = effective(profile.wrappedValue)
        PageStack {
            PageHeader(title: "Buttons", subtitle: model.scope(profile.wrappedValue, app: "is in front") ?? "Pick a button, then choose what it does.")
            ProfilePicker(profileID: $profileID)
            Beside(alignment: .center, spacing: scale.isCompact ? 14 : 8) {
                HStack(spacing: 8) {
                ForEach(buttons(profile.wrappedValue), id: \.self) { n in
                    Button { select(n) } label: {
                        Text(buttonName(n)).face(.system(size: 14, weight: .bold)).padding(.horizontal, 16 * scale.text).padding(.vertical, 9 * scale.text)
                            .background {
                                Capsule().fill(.white.opacity(0.09))
                                if selected == n { Capsule().fill(Theme.fill).matchedGeometryEffect(id: "chip", in: chip) }
                            }.contentShape(Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected == n ? .isSelected : [])
                }
                Button("Find mine", systemImage: "dot.radiowaves.left.and.right") { detecting = true }.buttonStyle(PillButtonStyle())
                }
                Spacer(minLength: 0)
                Picker("My mouse has", selection: Binding(get: { model.config.hasSideButtons }, set: setSideButtons)) {
                    Text("Side buttons").tag(true)
                    Text("Middle button only").tag(false)
                }.fixedSize().accessibilityLabel("My mouse has")
            }.reveal(1)
            Beside(spacing: 26 * scale.layout) {
                MouseStage(button: selected, actions: actions, onSelect: select).sized(width: 330, height: scale.isCompact ? 320 : 400)
                    .frame(maxWidth: scale.isCompact ? .infinity : nil).reveal(2)
                VStack(alignment: .leading, spacing: 26 * scale.layout) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack { Text("Click").face(.title3.bold()); Spacer(); HeldKeyPicker(key: $key) }
                        row(.click, actions, profile)
                        if let key { Text("With \(key.title) held. Anything you don't change works the same as without it.").face(.callout).foregroundStyle(Color.secondaryText) }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Hold and drag").face(.title3.bold())
                            Spacer()
                            if DragSet.matching(actions) == nil { Text("Custom").foregroundStyle(Color.secondaryText) }
                            Toggle("Hold and drag", isOn: Binding(get: { DragSet.matching(actions) != .off }, set: { choose($0 ? (selected == 2 ? .pages : .spaces) : .off, profile) }))
                                .labelsHidden().toggleStyle(.switch)
                        }
                        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                            GridRow { drag(.pages, actions, profile); drag(.spaces, actions, profile) }
                            GridRow { drag(.windows, actions, profile); drag(.media, actions, profile) }
                        }
                    }
                    HStack {
                        Text("Hold and scroll").face(.title3.bold())
                        Spacer()
                        let wheel = WheelSet.matching(actions)
                        if wheel == nil { Text("Custom").foregroundStyle(Color.secondaryText) }
                        Picker("Hold and scroll", selection: Binding(get: { wheel }, set: { if let w = $0 { choose(w, profile) } })) {
                            ForEach(WheelSet.allCases, id: \.self) { Text($0.title).tag(WheelSet?.some($0)) }
                        }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                }.reveal(3)
            }
            VStack(alignment: .leading, spacing: 14) {
                Button { withAnimation(.spring(duration: 0.4, bounce: 0.15)) { showsMore.toggle() } } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.right").face(.system(size: 12, weight: .bold)).rotationEffect(.degrees(showsMore ? 90 : 0))
                        Text("More options").face(.headline)
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint("Double-click, hold, two buttons together, separate directions and sensitivity")
                if showsMore {
                    Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                        GridRow { row(.doubleClick, actions, profile, titled: true); row(.hold, actions, profile, titled: true) }
                        GridRow { row(.dragLeft, actions, profile, titled: true); row(.dragRight, actions, profile, titled: true) }
                        GridRow { row(.dragUp, actions, profile, titled: true); row(.dragDown, actions, profile, titled: true) }
                        GridRow { row(.scrollUp, actions, profile, titled: true); row(.scrollDown, actions, profile, titled: true) }
                        if model.config.hasSideButtons {
                            GridRow { ForEach([2, 3, 4].filter { $0 != selected }.prefix(2), id: \.self) { n in row(Trigger.with(n)!, actions, profile, titled: true) } }
                        }
                        // macOS uses Shift with the wheel to scroll sideways, which looks the same as tilting it.
                        if selected == 2, key != .shift { GridRow { row(.tiltLeft, actions, profile, titled: true); row(.tiltRight, actions, profile, titled: true) } }
                    }.transition(.move(edge: .top).combined(with: .opacity))
                    if let key, !profile.wrappedValue.actions(for: selected, held: held).isEmpty {
                        Button("Clear the \(key.title) settings for this button", systemImage: "arrow.uturn.backward") {
                            withAnimation(.smooth) { profile.wrappedValue.mappings.removeAll { $0.button == selected && $0.held == held } }
                        }.buttonStyle(PillButtonStyle())
                    }
                    if isDefault { GestureFeel().transition(.opacity); SnapCard().transition(.opacity) }
                    if !isDefault, profile.wrappedValue.mappings.contains(where: { $0.button == selected }) {
                        Button("Clear this button's settings here", systemImage: "arrow.uturn.backward") {
                            withAnimation(.smooth) { profile.wrappedValue.mappings.removeAll { $0.button == selected } }
                        }.buttonStyle(PillButtonStyle())
                    }
                }
            }.clipped().reveal(4)
        }
        .sheet(isPresented: $detecting) { DetectSheet { n in if n > 2 { model.config.setSideButtons(true) }; select(n) } }
        .onAppear { if !model.config.hasSideButtons { selected = 2 } }
    }

    private func select(_ n: Int) { withAnimation(.spring(duration: 0.4, bounce: 0.3)) { selected = n } }
    private func setSideButtons(_ present: Bool) {
        withAnimation(.spring(duration: 0.4, bounce: 0.3)) { model.config.setSideButtons(present); if !present { selected = 2 } }
    }
    private func buttons(_ p: Profile) -> [Int] { !model.config.hasSideButtons ? [2] : Set([2, 3, 4, selected] + p.mappings.map(\.button)).sorted() }

    /// What the button does now, including anything inherited from All apps.
    private func effective(_ p: Profile) -> [Trigger: Action] {
        var result: [Trigger: Action] = [:]
        let chain = model.config.chain(app: p.bundleID, mouse: p.mouse)
        // Whoever gave the button back last counts, unless something more particular uses it.
        let from = chain.lastIndex { $0.usesNormally(selected) }.map { $0 + 1 } ?? 0
        if from == chain.count { return [.click: .passThrough] }
        for layer in held.isEmpty ? [[]] : [[], held] {
            for p in chain[from...] { result.merge(p.actions(for: selected, held: layer)) { $1 } }
        }
        return result
    }

    private func set(_ changes: [Trigger: Action?], _ profile: Binding<Profile>) {
        var p = profile.wrappedValue
        p.set(changes, button: selected, held: held)
        withAnimation(.spring(duration: 0.42, bounce: 0.24)) { profile.wrappedValue = p }
    }

    private func drag(_ choice: DragSet, _ actions: [Trigger: Action], _ profile: Binding<Profile>) -> some View {
        ChoiceTile(title: choice.title, detail: choice.detail, symbol: choice.symbol, isOn: DragSet.matching(actions) == choice, namespace: chosen) {
            choose(choice, profile)
        }
    }
    private func choose(_ choice: DragSet, _ profile: Binding<Profile>) {
        let empty = empty(profile)
        set(Dictionary(uniqueKeysWithValues: Trigger.drags.map { ($0, choice.actions[$0] ?? empty) }), profile)
    }

    /// In an app's own settings, or with a key held, an empty direction has to override what would happen otherwise.
    private func empty(_ profile: Binding<Profile>) -> Action? { profile.wrappedValue.isBase && held.isEmpty ? nil : .disabled }

    private func choose(_ choice: WheelSet, _ profile: Binding<Profile>) {
        let empty = empty(profile)
        set(Dictionary(uniqueKeysWithValues: Trigger.wheel.map { ($0, choice.actions[$0] ?? empty) }), profile)
    }

    private func row(_ t: Trigger, _ actions: [Trigger: Action], _ profile: Binding<Profile>, titled: Bool = false) -> some View {
        let own = profile.wrappedValue.actions(for: selected, held: held)[t]
        let shown = actions[t], isSame = key != nil && own == nil
        return ActionMenu(action: Binding(get: { own }, set: { set([t: $0], profile) }), allowsNormal: !profile.wrappedValue.isBase && held.isEmpty) {
            HStack(spacing: 13) {
                Image(systemName: shown?.symbol ?? "circle.dashed").face(.system(size: 18, weight: .bold)).contentTransition(.symbolEffect(.replace))
                    .sized(width: 44, height: 44).background(shown == nil || isSame ? .white.opacity(0.12) : Theme.accent, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    if titled { Text(t.title).face(.callout).foregroundStyle(Color.secondaryText) }
                    Text(shown?.title ?? (t == .click ? "Normal click" : "Nothing")).face(.system(size: 15, weight: .bold)).lineLimit(1).contentTransition(.opacity)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").face(.system(size: 12, weight: .bold)).foregroundStyle(Color.secondaryText)
            }
            .padding(.horizontal, 14).frame(maxWidth: .infinity).sized(height: 68)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .accessibilityLabel("\(buttonName(selected))\(key.map { " with \($0.title)" } ?? ""), \(t.title): \(shown?.title ?? "not set")")
    }
}

extension WheelSet {
    var title: String {
        switch self {
        case .off: "Off"
        case .volume: "Volume"
        case .zoom: "Zoom"
        case .tabs: "Tabs"
        }
    }
}

extension DragSet {
    var title: String {
        switch self {
        case .pages: "Pages"
        case .spaces: "Spaces"
        case .windows: "Windows"
        case .media: "Media"
        case .off: "Off"
        }
    }
    var detail: String {
        switch self {
        case .pages: "Back and forward"
        case .spaces: "Switch desktops"
        case .windows: "Snap to a side"
        case .media: "Volume and tracks"
        case .off: "Dragging does nothing"
        }
    }
    var symbol: String {
        switch self {
        case .pages: "arrow.left.arrow.right"
        case .spaces: "rectangle.3.group.fill"
        case .windows: "rectangle.split.2x1.fill"
        case .media: "playpause.fill"
        case .off: "circle.slash"
        }
    }
}

/// The mouse acts out the chosen gestures once whenever they change, then rests.
struct MouseStage: View {
    var button: Int
    var actions: [Trigger: Action]
    var onSelect: (Int) -> Void
    @Local var active: Trigger? = nil
    @Environment(\.uiScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let directions: [(Trigger, CGVector)] = [(.dragLeft, CGVector(dx: -1, dy: 0)), (.dragUp, CGVector(dx: 0, dy: -1)),
                                                            (.dragRight, CGVector(dx: 1, dy: 0)), (.dragDown, CGVector(dx: 0, dy: 1))]
    private var drags: [Trigger: Action] { actions.filter { Trigger.drags.contains($0.key) && $0.value != .disabled } }

    var body: some View {
        GeometryReader { g in
            let c = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
            let push = Self.directions.first { $0.0 == active }?.1 ?? .zero
            ZStack {
                ForEach(Self.directions, id: \.0) { t, v in
                    let end = CGPoint(x: c.x + v.dx * (c.x - 28 * scale.layout), y: c.y + v.dy * (c.y - 26 * scale.layout)), action = drags[t]
                    ForEach(0..<3, id: \.self) { i in
                        Tendril(end: end, bend: Double(i - 1) * 26 * scale.layout).trim(from: 0, to: action == nil ? 0 : 1)
                            .stroke(Theme.accent.opacity(active == t ? 1 : i == 1 ? 0.75 : 0.35), style: StrokeStyle(lineWidth: (i == 1 ? 3 : 1.4) * scale.layout, lineCap: .round))
                    }
                    Image(systemName: action?.symbol ?? "circle").face(.system(size: 19, weight: .bold)).contentTransition(.symbolEffect(.replace))
                        .sized(width: 50, height: 50)
                        .background { Circle().fill(Theme.base); Circle().fill(active == t ? Theme.accent : .white.opacity(0.16)) }
                        .scaleEffect(active == t && !reduceMotion ? 1.22 : 1)
                        .scaleEffect(action == nil ? 0.4 : 1).opacity(action == nil ? 0 : 1)
                        .position(end).help(action?.title ?? "")
                        .accessibilityLabel(action.map { "\(t.title): \($0.title)" } ?? "").accessibilityHidden(action == nil)
                }
                MouseArt(selected: button, onSelect: onSelect).scaleEffect(0.86 * scale.layout)
                    .offset(x: reduceMotion ? 0 : push.dx * 20, y: reduceMotion ? 0 : push.dy * 16).position(c)
            }
        }
        .accessibilityElement(children: .contain)
        .task(id: "\(button)\(drags.keys.map(\.rawValue).sorted())\(DragSet.matching(actions)?.rawValue ?? "")") {
            active = nil
            guard !drags.isEmpty, (try? await Task.sleep(for: .milliseconds(450))) != nil else { return }
            for (t, _) in Self.directions where drags[t] != nil {
                withAnimation(.spring(duration: 0.32, bounce: 0.35)) { active = t }
                guard (try? await Task.sleep(for: .milliseconds(380))) != nil else { return }
            }
            withAnimation(.spring(duration: 0.5, bounce: 0.3)) { active = nil }
        }
    }
}

/// A curved line of light from the mouse to one action.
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
    var allowsNormal = false
    @ViewBuilder var label: Content
    @Local var editor: ActionEditor? = nil

    var body: some View {
        Menu {
            if let current = editorForCurrent { Button("Edit…", systemImage: "pencil") { editor = current }; Divider() }
            ForEach(SystemAction.groups, id: \.0) { group in
                Menu(group.0) { ForEach(group.1, id: \.self) { a in item(.system(a)) } }
            }
            Menu("Window") {
                ForEach(SnapPosition.groups, id: \.0) { group in Menu(group.0) { ForEach(group.1, id: \.self) { item(.snap($0), $0.title) } } }
                Divider()
                ForEach(SnapPosition.others, id: \.self) { item(.snap($0), $0.title) }
            }
            Divider()
            Button("Keyboard shortcut…", systemImage: "keyboard") { editor = .key }
            Button("Open an app…", systemImage: "app.badge") { if let url = chooseApp() { action = .openApp(path: url.path, bundleID: Bundle(url: url)?.bundleIdentifier) } }
            Button("Open a file or folder…", systemImage: "folder") { if let url = chooseFile() { action = .openFile(path: url.path) } }
            Button("Open a website…", systemImage: "globe") { editor = .website }
            Button("Type text…", systemImage: "character.cursor.ibeam") { editor = .text }
            Button("Run an Apple Shortcut…", systemImage: "square.2.layers.3d") { editor = .shortcut }
            if allowsMacro { Button("Macro…", systemImage: "list.number") { editor = .macro } }
            Divider()
            if allowsNormal { item(.passThrough) }
            item(.disabled)
            if allowsMacro, action != nil { Button("Clear", systemImage: "xmark") { action = nil } }
        } label: { label }
        .menuStyle(.button).buttonStyle(TileButtonStyle()).menuIndicator(.hidden)
        .sheet(item: $editor) { e in
            switch e {
            case .key: KeySheet { action = .key($0) }
            case .shortcut: ShortcutSheet(name: { if case .shortcut(let n) = action { n } else { "" } }()) { action = .shortcut(name: $0) }
            case .website: TextSheet(title: "Open a website", prompt: "apple.com", symbol: "globe", text: { if case .openWebsite(let s) = action { s } else { "" } }(), isValid: { Website.url($0) != nil }) { action = .openWebsite($0) }
            case .text: TextSheet(title: "Type text", note: "Up to \(Typing.limit.formatted()) characters. Don't use this for passwords, because Scurry's settings file isn't encrypted.", lines: true, text: { if case .typeText(let s) = action { s } else { "" } }(), isValid: { !$0.isEmpty && $0.count <= Typing.limit }) { action = .typeText($0) }
            case .macro: MacroSheet(steps: { if case .macro(let s) = action { s } else { [] } }()) { action = .macro($0) }
            }
        }
    }
    private func item(_ a: Action, _ title: String? = nil) -> some View { Button(title ?? a.title, systemImage: a.symbol) { action = a } }
    private var editorForCurrent: ActionEditor? {
        switch action {
        case .key: .key
        case .shortcut: .shortcut
        case .macro: .macro
        case .openWebsite: .website
        case .typeText: .text
        default: nil
        }
    }
}

enum ActionEditor: String, Identifiable { case key, shortcut, macro, website, text; var id: Self { self } }

struct SheetFrame<Content: View>: View {
    var title: String, width: CGFloat = 460
    @ViewBuilder var content: Content
    @EnvironmentObject private var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).face(.system(size: 20, weight: .bold)).accessibilityAddTraits(.isHeader)
            content
        }
        .face(.body).padding(24).sized(width: width).foregroundStyle(.white).tint(Theme.accent).background(Theme.base)
        .controlSize(model.textSize == .larger ? .extraLarge : model.textSize == .large ? .large : .regular)
        .environment(\.uiScale, UIScale(zoom: model.textSize.rawValue))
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
                Image(systemName: "computermouse.fill").face(.system(size: 52)).symbolEffect(.pulse)
                    .sized(width: 120, height: 120).glass(Circle(), tint: Theme.surface.opacity(0.4))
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
            Text(combo?.label ?? "Waiting for keys…").face(.system(size: 26, weight: .semibold))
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
    @Local var names: [String]? = []
    @Local var isLoading = true
    var done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    init(name: String, done: @escaping (String) -> Void) { _name = Local(wrappedValue: name); self.done = done }
    var body: some View {
        let all = names ?? [], found = all.contains(name) || name.isEmpty ? all : all.filter { $0.localizedCaseInsensitiveContains(name) }
        SheetFrame(title: "Run an Apple Shortcut") {
            InputField(prompt: "Search, or type a name exactly", text: $name, symbol: "square.2.layers.3d")
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(found, id: \.self) { n in
                        Button { name = n } label: {
                            HStack { Text(n).lineLimit(1); Spacer(); if n == name { Image(systemName: "checkmark").fontWeight(.bold) } }
                                .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Rectangle())
                                .background(n == name ? Theme.fill : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }.buttonStyle(.plain).accessibilityAddTraits(n == name ? .isSelected : [])
                    }
                    if found.isEmpty {
                        Text(isLoading ? "Looking for your Shortcuts…" : names == nil ? "Your Shortcuts can't be listed, so type the name." : all.isEmpty ? "You don't have any Shortcuts yet." : "No Shortcut matches.")
                            .foregroundStyle(Color.secondaryText).padding(.top, 16)
                    }
                }.padding(8)
            }.sized(height: 200).background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack { Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { done(name.trimmingCharacters(in: .whitespaces)); dismiss() }.keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || name.hasPrefix("-") || (!all.isEmpty && !all.contains(name.trimmingCharacters(in: .whitespaces)))) }
        }
        .task { names = await Task.detached { Shortcuts.list() }.value; isLoading = false }
    }
}

/// One thing to type in, for a website address or for text.
struct TextSheet: View {
    var title: String, prompt = "", note = "", symbol = "", lines = false
    @Local var text: String
    var isValid: (String) -> Bool, done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    init(title: String, prompt: String = "", note: String = "", symbol: String = "", lines: Bool = false, text: String, isValid: @escaping (String) -> Bool, done: @escaping (String) -> Void) {
        self.title = title; self.prompt = prompt; self.note = note; self.symbol = symbol; self.lines = lines
        _text = Local(wrappedValue: text); self.isValid = isValid; self.done = done
    }
    var body: some View {
        SheetFrame(title: title) {
            if lines { NoteField(label: title, text: $text, height: 120) } else { InputField(prompt: prompt, text: $text, symbol: symbol) }
            if !note.isEmpty { Text(note).face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
            HStack { Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { done(text); dismiss() }.keyboardShortcut(lines ? nil : .defaultAction).disabled(!isValid(text)) }
        }
    }
}

struct MacroSheet: View {
    @EnvironmentObject var model: AppModel
    @Local var steps: [MacroStep]
    /// Seconds until a test starts.
    @Local var countdown = 0
    @Local var test: Task<Void, Never>? = nil
    var done: ([MacroStep]) -> Void
    @Environment(\.dismiss) private var dismiss
    init(steps: [MacroStep], done: @escaping ([MacroStep]) -> Void) { _steps = Local(wrappedValue: steps); self.done = done }
    var body: some View {
        SheetFrame(title: "Macro") {
            Text("Steps run from top to bottom. To stop a macro, use its button again or pause Scurry.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach($steps) { $step in
                        HStack {
                            VStack(spacing: 0) {
                                move(step, -1, "Move step up", "chevron.up")
                                move(step, 1, "Move step down", "chevron.down")
                            }
                            ActionMenu(action: Binding(get: { step.action }, set: { step.action = $0 ?? .disabled }), allowsMacro: false) {
                                Label(step.action.title, systemImage: step.action.symbol).lineLimit(1).padding(.vertical, 4)
                            }
                            Spacer(minLength: 0)
                            Stepper("wait \(step.delayMs) ms", value: $step.delayMs, in: 0...10_000, step: 50).face(.caption).fixedSize()
                            Button("Remove step", systemImage: "minus.circle.fill") {
                                let id = step.id
                                withAnimation(.smooth) { steps.removeAll { $0.id == id } }
                            }.labelStyle(.iconOnly).buttonStyle(.plain)
                        }
                    }
                }
            }.sized(height: 220)
            if countdown > 0 { Text("Click the window to try it in. Starting in \(countdown)…").face(.headline).contentTransition(.numericText()) }
            HStack {
                Button("Add step", systemImage: "plus") { withAnimation(.smooth) { steps.append(MacroStep(action: .system(.copy))) } }.disabled(steps.count >= 50)
                Button(countdown > 0 ? "Stop" : "Test", systemImage: countdown > 0 ? "stop.fill" : "play.fill", action: startTest).disabled(steps.isEmpty)
                    .help("Runs these steps after three seconds, so you can switch to another window.")
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { done(steps); dismiss() }.keyboardShortcut(.defaultAction).disabled(steps.isEmpty)
            }
        }
        .onDisappear { test?.cancel() }
    }

    private func move(_ step: MacroStep, _ by: Int, _ title: String, _ symbol: String) -> some View {
        let i = steps.firstIndex { $0.id == step.id } ?? 0
        return Button(title, systemImage: symbol) { withAnimation(.smooth) { steps.swapAt(i, i + by) } }
            .labelStyle(.iconOnly).buttonStyle(.plain).face(.system(size: 9, weight: .bold)).frame(width: 20, height: 13).contentShape(Rectangle())
            .disabled(!steps.indices.contains(i + by)).opacity(steps.indices.contains(i + by) ? 1 : 0.3)
    }
    private func startTest() {
        test?.cancel()
        if countdown > 0 { countdown = 0; return }
        test = Task {
            for n in [3, 2, 1] {
                withAnimation(.smooth) { countdown = n }
                guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            }
            withAnimation(.smooth) { countdown = 0 }
            model.test(steps)
        }
    }
}
