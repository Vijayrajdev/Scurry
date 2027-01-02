import ScurryCore
import SwiftUI

/// Your desk: the monitor, the keyboard and the mouse. Choose the one you want to change.
struct HomePage: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page
    @ObservedObject var displays: DisplayController
    @ObservedObject var keyboards: KeyboardController
    @Local var pointed: Page.Area? = nil
    @Environment(\.uiScale) private var scale

    var body: some View {
        let k = scale.layout, side = (scale.isCompact ? 28 : 40) * k
        ZStack {
            DeskScene(changed: changedKeys, hasSideButtons: model.config.hasSideButtons, pointed: pointed, top: 52 + (model.status == .active ? 40 : 58) * k, bottom: (scale.isCompact ? 122 : 108) * k,
                      onPoint: { a in withAnimation(.smooth(duration: 0.18)) { pointed = a } }, onSelect: go)
                .ignoresSafeArea()
            VStack(spacing: 14 * k) {
                VStack(spacing: 2) {
                    // The footer already says that Scurry is on.
                    Text(model.status == .active ? "Choose what you want to change" : model.status.title).face(.system(size: 17, weight: .bold)).contentTransition(.opacity)
                    if model.status != .active { Text(explanation).foregroundStyle(Color.secondaryText).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
                }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader).allowsHitTesting(false)
                if model.status == .needsPermission { Button("Open Accessibility settings") { model.requestPermission() }.buttonStyle(PillButtonStyle(prominent: true)) }
                if model.updates.card != nil { UpdateCard(updates: model.updates).modifier(OverRoom()) }
                if !model.otherMouseApps.isEmpty {
                    Notice(symbol: "exclamationmark.triangle", title: "\(model.otherMouseApps.formatted(.list(type: .and))) \(model.otherMouseApps.count == 1 ? "is" : "are") running too",
                           detail: "Two apps changing the same mouse can make scrolling jumpy and buttons act twice. Quit one, or turn off what they share.").modifier(OverRoom())
                }
                Spacer(minLength: 0)
                HStack(spacing: 14 * k) {
                    place(.displays, displayState)
                    place(.keyboard, keyboardState)
                    place(.mouse, mouseState)
                }.fixedSize(horizontal: false, vertical: true)
            }
            .padding(.init(top: 10 * k, leading: side, bottom: 20 * k, trailing: side)).frame(maxWidth: 940 * k)
        }.animation(.smooth, value: model.status)
    }

    /// One thing on the desk, in words.
    private func place(_ area: Page.Area, _ detail: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20 * scale.layout, style: .continuous)
        return Button { go(area) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(area == .displays ? "Displays" : area.rawValue).face(.system(size: 15, weight: .semibold))
                    Text(detail).foregroundStyle(Color.secondaryText).multilineTextAlignment(.leading).lineLimit(2)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").face(.system(size: 11, weight: .semibold)).foregroundStyle(Color.secondaryText).accessibilityHidden(true)
            }
            .padding(.horizontal, 18 * scale.layout).padding(.vertical, 14 * scale.layout).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).contentShape(shape)
        }
        .buttonStyle(.plain).glass(shape, interactive: true)
        .overlay(shape.strokeBorder(Theme.accent, lineWidth: 2).opacity(pointed == area ? 1 : 0))
        .onHover { inside in withAnimation(.smooth(duration: 0.18)) { pointed = inside ? area : nil } }
    }
    private func go(_ area: Page.Area) { page = area.pages[0] }

    private var changedKeys: Set<Key> { Set(model.isPaused ? [] : keyboards.keyboards.flatMap { model.config.keyboard.swaps(for: $0.keyboard) }.map(\.from)) }
    private var displayState: String {
        guard model.config.displays.isOn else { return "Left to macOS" }
        guard let s = displays.adjustable.first(where: { !$0.isBuiltIn }) else { return displays.isLooking ? "Looking for monitors…" : "No external monitor" }
        return s.levels.brightness.map { "\(s.name), \($0.percent) brightness" } ?? s.name
    }
    private var keyboardState: String {
        let c = model.config.keyboard
        guard c.isOn else { return "Left to macOS" }
        guard let k = keyboards.keyboards.first(where: { !$0.keyboard.isBuiltIn }) else { return c.shortcuts.isEmpty ? "No external keyboard" : count(c.shortcuts.count, "shortcut") }
        let n = c.swaps(for: k.keyboard).count
        return "\(k.name), " + (n == 0 ? "no keys changed" : count(n, "key") + " changed")
    }
    private var mouseState: String {
        let n = model.config.defaultProfile.mappings.filter { ($0.button == 2 || model.config.hasSideButtons) && $0.action != .disabled }.count
        let feel = (model.config.defaultProfile.scroll ?? ScrollSettings())
        return "\(feel.smooth ? "Smooth" : "Standard") scrolling, \(count(n, "gesture"))"
    }
    private func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    private var explanation: String {
        switch model.status {
        case .active: "Choose what you want to change."
        case .paused: "Your mouse, keyboards and displays are as macOS has them."
        case .needsPermission: "macOS needs your permission before Scurry can change what your mouse does."
        case .failed: "Turn Scurry off and on again in System Settings, under Privacy & Security, Accessibility."
        }
    }
}

/// A message on top of the room, on glass so the words stay easy to read.
private struct OverRoom: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 18).padding(.bottom, 16).glass(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// A message about something outside Scurry.
struct Notice: View {
    var symbol: String, title: String, detail: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).face(.system(size: 16, weight: .semibold)).sized(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).face(.headline)
                Text(detail).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
        }.card()
    }
}

/// How Scurry itself behaves.
struct GeneralPage: View {
    @EnvironmentObject var model: AppModel
    @Local var confirmsRemoval = false
    var body: some View {
        PageStack {
            PageHeader(title: "General", subtitle: "How Scurry itself behaves.")
            VStack(alignment: .leading, spacing: 18) {
                Toggle("Open Scurry at login", isOn: Binding(get: { model.launchesAtLogin }, set: model.setLaunchAtLogin))
                option("Show icon in the menu bar", "If you hide it, open Scurry from Applications or Spotlight to get back here.", $model.showsMenuBarIcon)
                HStack {
                    VStack(alignment: .leading, spacing: 2) { Text("Text size"); Text("For the words and controls in Scurry's own windows.").face(.callout).foregroundStyle(Color.secondaryText) }.accessibilityHidden(true)
                    Spacer(minLength: 12)
                    Picker("Text size", selection: $model.textSize) { ForEach(TextSize.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }.toggleStyle(TrailingSwitchStyle()).card()
            VersionCard(updates: model.updates)
            BackupCard()
            Beside(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Start again, or say goodbye").face(.system(size: 15, weight: .semibold))
                    Text("See the setup guide again, or clear what Scurry has saved.").foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button("Setup guide") { withAnimation(.smooth) { model.showsGuide = true } }.buttonStyle(PillButtonStyle())
                    Button("Remove Scurry's data…") { confirmsRemoval = true }.buttonStyle(PillButtonStyle())
                }
            }.card()
        }
        .alert("Remove Scurry's data?", isPresented: $confirmsRemoval) {
            Button("Remove and Quit", role: .destructive) { model.removeData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes your settings, gestures, shortcuts and macros, and stops Scurry opening at login. You can't undo it.\n\nScurry then quits and shows itself in Finder, so you can drag it to the Trash. If it's still listed in Accessibility settings, remove it there with the − button.")
        }
    }
}
