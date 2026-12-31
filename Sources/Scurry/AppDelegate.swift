import AppKit
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var model: AppModel!
    private var statusItem: NSStatusItem!
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies would both process every event.
        let me = NSRunningApplication.current
        if let id = Bundle.main.bundleIdentifier,
           let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != me }) {
            other.activate(); NSApp.terminate(nil); return
        }
        model = AppModel()
        NSApp.mainMenu = makeMainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "computermouse.fill", accessibilityDescription: "Scurry")
        let menu = NSMenu(); menu.delegate = self
        statusItem.menu = menu
        if model.status == .needsApproval || model.status == .needsPermission { showWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { showWindow(); return true }
    func applicationWillTerminate(_ notification: Notification) { model?.saveNow() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let info = NSMenuItem(title: model.status.title, action: nil, keyEquivalent: ""); info.isEnabled = false
        menu.addItem(info); menu.addItem(.separator())
        if model.status == .active || model.status == .paused {
            add(menu, model.isPaused ? "Resume" : "Pause", #selector(togglePause), "")
        }
        add(menu, "Settings…", #selector(showWindow), ",")
        add(menu, "Send Feedback…", #selector(showSupport), "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Scurry", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key); item.target = self; menu.addItem(item)
    }

    @objc private func togglePause() { model.isPaused.toggle() }

    @objc private func toggleSidebar() { withAnimation(.smooth(duration: 0.25)) { model.hidesSidebar.toggle() } }
    @objc private func showSupport() { model.requestedPage = .support; showWindow() }

    @objc private func showWindow() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 780),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Scurry"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            // An empty toolbar gives the window buttons Apple's standard inset, inside the sidebar.
            let bar = NSToolbar(identifier: "main"); bar.showsBaselineSeparator = false
            w.toolbar = bar; w.toolbarStyle = .unified; w.titlebarSeparatorStyle = .none
            w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named: .darkAqua)
            w.backgroundColor = NSColor(Theme.base)
            w.contentMinSize = NSSize(width: 1000, height: 660)
            w.contentView = NSHostingView(rootView: RootView().environmentObject(model))
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// Dropping the window frees its views, so the app costs almost nothing in the background.
    func windowWillClose(_ notification: Notification) {
        model.engine.captureNextButton(nil)
        window = nil
        model.playedEntrance = false
        NSApp.setActivationPolicy(.accessory)
    }

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [(String, Selector, String)]) {
            let item = NSMenuItem(), menu = NSMenu(title: title)
            for (t, a, k) in items { menu.addItem(withTitle: t, action: a, keyEquivalent: k) }
            item.submenu = menu; main.addItem(item)
        }
        submenu("Scurry", [("Settings…", #selector(showWindow), ","), ("Hide Scurry", #selector(NSApplication.hide(_:)), "h"), ("Quit Scurry", #selector(NSApplication.terminate(_:)), "q")])
        submenu("Edit", [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
                         ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
        submenu("View", [("Show or Hide Sidebar", #selector(toggleSidebar), "")])
        submenu("Window", [("Close", #selector(NSWindow.performClose(_:)), "w"), ("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")])
        return main
    }
}
