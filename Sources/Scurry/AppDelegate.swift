import ScurryCore
import AppKit
import ScurryCore
import Combine
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var model: AppModel!
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private var iconSetting: AnyCancellable?
    private var iconState: AnyCancellable?
    private var updateState: AnyCancellable?
    private var sizeSetting: AnyCancellable?
    private var panel: PanelWindow?
    private var panelClosed = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies would both process every event.
        let me = NSRunningApplication.current
        if let id = Bundle.main.bundleIdentifier,
           let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != me }) {
            other.activate(); NSApp.terminate(nil); return
        }
        Looks.saved.apply()
        model = AppModel()
        model.showWindow = { [weak self] in self?.showWindow() }
        NSApp.mainMenu = makeMainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(iconClicked)
        statusItem.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        updateIcon()
        // Published values change just after this fires, so look on the next turn.
        iconState = model.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.updateIcon() }
        updateState = model.updates.$newer.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.updateIcon() }
        iconSetting = model.$showsMenuBarIcon.sink { [weak self] in self?.statusItem.isVisible = $0 }
        sizeSetting = model.$textSize.dropFirst().sink { [weak self] in self?.fitWindow($0) }
        // Without an icon, opening Scurry yourself has to show something. Opening at login stays quiet.
        let atLogin = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        let afterLanguage = UserDefaults.standard.bool(forKey: "opensWindowOnce"); UserDefaults.standard.removeObject(forKey: "opensWindowOnce")
        if afterLanguage || model.status == .needsPermission || model.showsGuide || (!model.showsMenuBarIcon && !atLogin) { showWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { showWindow(); return true }
    /// Links that Shortcuts, or anything else, opens. The first one asks.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls.prefix(5) { if model != nil { model.open(url) } else { DispatchQueue.main.async { [weak self] in self?.model?.open(url) } } }
    }
    func applicationWillTerminate(_ notification: Notification) { model?.saveNow(); model?.handBack(); model?.finishRemoving() }

    /// The S when on, a fainter one when paused, and a hand when something needs doing.
    private func updateIcon() {
        let name = switch model.status { case .active: "on"; case .paused: "paused"; default: "hand.raised.fill" }
        let newer = model.updates.newer
        let title = newer.map { L("\(model.status.title). Version \($0.description) is available") } ?? model.status.title
        guard let b = statusItem.button, b.image?.name() != name || b.toolTip != title else { return }
        let symbol = name == "hand.raised.fill" ? NSImage(systemSymbolName: name, accessibilityDescription: nil) : ScurryMark.menuBar(isOn: name == "on")
        let image = newer == nil ? symbol : symbol.map(Self.dotted)
        image?.accessibilityDescription = "Scurry, \(title)"
        image?.setName(name)
        b.image = image; b.toolTip = title
    }

    /// The icon with a small dot, for a new version. It still follows the menu bar's colour.
    private static func dotted(_ symbol: NSImage) -> NSImage {
        let size = NSSize(width: symbol.size.width + 5, height: symbol.size.height)
        let image = NSImage(size: size, flipped: false) { _ in
            symbol.draw(at: NSPoint(x: 2.5, y: 0), from: .zero, operation: .sourceOver, fraction: 1)
            let dot = NSRect(x: size.width - 5, y: size.height - 6, width: 5, height: 5)
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: dot.insetBy(dx: -1.5, dy: -1.5)).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            NSColor.black.setFill(); NSBezierPath(ovalIn: dot).fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// A click opens the panel. A right click or Control-click opens a plain menu.
    @objc private func iconClicked() {
        guard let button = statusItem.button else { return }
        if let e = NSApp.currentEvent, e.type == .rightMouseDown || e.modifierFlags.contains(.control) {
            let menu = NSMenu(); menu.delegate = self
            statusItem.menu = menu; button.performClick(nil); statusItem.menu = nil
            return
        }
        if let panel { panel.dismiss(); return }
        // The click that dismissed the panel also lands here.
        guard Date().timeIntervalSince(panelClosed) > 0.25 else { return }
        let zoom = model.textSize.rawValue
        let content = MenuPanel(displays: model.displays, keyboards: model.keyboards) { [weak self] page in
            self?.panel?.dismiss()
            if let page { self?.model.requestedPage = page }
            self?.showWindow()
        }.environmentObject(model).environment(\.uiScale, UIScale(zoom: zoom))
        let p = PanelWindow(width: MenuPanel.width * zoom, content: content) { [weak self] in
            guard let self else { return }
            panel = nil; panelClosed = Date()
        }
        panel = p
        p.show(under: button)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let info = NSMenuItem(title: model.status.title, action: nil, keyEquivalent: ""); info.isEnabled = false
        menu.addItem(info)
        if let v = model.updates.newer { add(menu, L("Get Scurry \(v)…"), #selector(getUpdate), "") }
        menu.addItem(.separator())
        if model.status == .active || model.status == .paused {
            add(menu, model.isPaused ? L("Resume") : L("Pause"), #selector(togglePause), "")
        }
        add(menu, L("Open Scurry…"), #selector(showWindow), "")
        add(menu, L("Settings…"), #selector(showGeneral), ",")
        add(menu, L("Send Feedback…"), #selector(showSupport), "")
        menu.addItem(.separator())
        menu.addItem(withTitle: L("Quit Scurry"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key); item.target = self; menu.addItem(item)
    }

    private func addPage(_ menu: NSMenu, _ p: Page) {
        let item = menu.addItem(withTitle: p.title, action: #selector(showPage(_:)), keyEquivalent: p.number.flatMap { $0 < 10 ? String($0) : nil } ?? "")
        item.target = self; item.representedObject = p.rawValue
    }

    @objc private func showGeneral() { model.requestedPage = .general; showWindow() }

    @objc private func togglePause() { model.isPaused.toggle() }

    @objc private func getUpdate() { if Installer.usesHomebrew { NSWorkspace.shared.open(Links.download) } else { Installer.update() } }

    @objc private func showGuide() { model.showsGuide = true; showWindow() }

    @objc private func showSupport() { model.requestedPage = .support; showWindow() }

    @objc private func showWindow() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 740),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Scurry"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.isReleasedWhenClosed = false
            w.backgroundColor = NSColor(Theme.base)
            w.contentMinSize = model.textSize.smallestWindow
            let host = NSHostingView(rootView: RootView().environmentObject(model))
            // The window decides its own size.
            host.sizingOptions = []
            host.sceneBridgingOptions = [.toolbars]
            w.contentView = host
            w.delegate = self
            // Smaller Macs, and large text, don't always have room for the usual size.
            if let room = NSScreen.main?.visibleFrame.size {
                w.setContentSize(NSSize(width: max(min(1040, room.width - 40), w.contentMinSize.width), height: max(min(740, room.height - 40), w.contentMinSize.height)))
            }
            w.center()
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// Larger text needs a larger window to stay readable.
    private func fitWindow(_ size: TextSize) {
        guard let w = window else { return }
        w.contentMinSize = size.smallestWindow
        guard !model.isFullScreen, let now = w.contentView?.frame.size, now.width < w.contentMinSize.width || now.height < w.contentMinSize.height else { return }
        w.setContentSize(NSSize(width: max(now.width, w.contentMinSize.width), height: max(now.height, w.contentMinSize.height)))
        if let area = w.screen?.visibleFrame { w.setFrameOrigin(NSPoint(x: max(area.minX, min(w.frame.minX, area.maxX - w.frame.width)), y: max(area.minY, min(w.frame.minY, area.maxY - w.frame.height)))) }
    }

    @objc private func showPage(_ item: NSMenuItem) {
        guard !model.showsGuide, let page = item.representedObject.flatMap({ $0 as? String }).flatMap(Page.init) else { return }
        model.requestedPage = page
        showWindow()
    }

    func windowWillEnterFullScreen(_ notification: Notification) { setFullScreen(true) }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { setFullScreen(false) }
    func windowWillExitFullScreen(_ notification: Notification) { setFullScreen(false) }
    func windowDidFailToExitFullScreen(_ window: NSWindow) { setFullScreen(true) }
    private func setFullScreen(_ on: Bool) {
        withAnimation(.smooth(duration: 0.35)) { model.isFullScreen = on }
    }

    /// Dropping the window frees its views, so the app costs almost nothing in the background.
    func windowWillClose(_ notification: Notification) {
        model.engine.captureNextButton(nil)
        model.engine.trySettings(nil)
        model.practise(nil)
        window = nil
        DeskView.forget(); MouseStage.seen = ""
        model.isFullScreen = false
        NSApp.setActivationPolicy(.accessory)
    }

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [(String, Selector, String)]) {
            let item = NSMenuItem(), menu = NSMenu(title: title)
            for (t, a, k) in items { menu.addItem(withTitle: t, action: a, keyEquivalent: k) }
            item.submenu = menu; main.addItem(item)
        }
        submenu("Scurry", [(L("Settings…"), #selector(showGeneral), ","), (L("Pause or Resume"), #selector(togglePause), "p"), (L("Setup Guide…"), #selector(showGuide), ""), (L("Send Feedback…"), #selector(showSupport), ""), (L("Hide Scurry"), #selector(NSApplication.hide(_:)), "h"), (L("Quit Scurry"), #selector(NSApplication.terminate(_:)), "q")])
        submenu(L("Edit"), [(L("Undo"), Selector(("undo:")), "z"), (L("Cut"), #selector(NSText.cut(_:)), "x"), (L("Copy"), #selector(NSText.copy(_:)), "c"),
                         (L("Paste"), #selector(NSText.paste(_:)), "v"), (L("Select All"), #selector(NSText.selectAll(_:)), "a")])
        submenu(L("View"), [(L("Enter or Exit Full Screen"), #selector(NSWindow.toggleFullScreen(_:)), "f")])
        if let view = main.items.last?.submenu {
            view.items.first?.keyEquivalentModifierMask = [.command, .control]
            view.addItem(.separator())
            for a in Page.Area.allCases {
                for p in a.pages { addPage(view, p) }
                view.addItem(.separator())
            }
            for p in Page.footer where p != .general { addPage(view, p) }
        }
        submenu(L("Window"), [(L("Close"), #selector(NSWindow.performClose(_:)), "w"), (L("Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m")])
        return main
    }
}
