import AppKit
import SwiftUI

/// The window behind the menu bar panel. NSPopover draws a gray frame of its own that can show at the
/// edges, so Scurry uses a plain window and draws all of it.
final class PanelWindow: NSPanel {
    /// Clear space around the panel for its shadow. The system's own shadow adds a light outline.
    static let shadowRoom: CGFloat = 28
    private var onClose: (() -> Void)?
    private var outsideClicks: Any?
    private static var animates: Bool { !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init<Content: View>(size: NSSize, content: Content, onClose: @escaping () -> Void) {
        self.onClose = onClose
        super.init(contentRect: NSRect(x: 0, y: 0, width: size.width + Self.shadowRoom * 2, height: size.height + Self.shadowRoom * 2), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        appearance = NSAppearance(named: .darkAqua)
        level = .popUpMenu; hidesOnDeactivate = false; animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let host = NSHostingView(rootView: content.frame(width: size.width, height: size.height).clipShape(shape)
            .background { shape.inset(by: 1).fill(Theme.base).shadow(color: .black.opacity(0.45), radius: 12, y: 5) }
            .padding(Self.shadowRoom))
        host.sizingOptions = []; host.safeAreaRegions = []
        contentView = host
    }
    override var canBecomeKey: Bool { true }

    /// Opens centred under the menu bar icon, moved sideways if it would leave the screen.
    func show(under button: NSStatusBarButton) {
        guard let bar = button.window else { return }
        let icon = bar.convertToScreen(button.convert(button.bounds, to: nil))
        var origin = NSPoint(x: icon.midX - frame.width / 2, y: icon.minY - 6 - frame.height + Self.shadowRoom)
        if let area = (bar.screen ?? NSScreen.main)?.visibleFrame { origin.x = max(area.minX + 8 - Self.shadowRoom, min(origin.x, area.maxX - frame.width - 8 + Self.shadowRoom)) }
        setFrameOrigin(NSPoint(x: origin.x.rounded(), y: origin.y.rounded()))
        alphaValue = Self.animates ? 0 : 1
        makeKeyAndOrderFront(nil)
        if Self.animates { NSAnimationContext.runAnimationGroup { $0.duration = 0.14; animator().alphaValue = 1 } }
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in self?.dismiss() }
    }

    func dismiss() {
        guard let done = onClose else { return }
        onClose = nil
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        ignoresMouseEvents = true
        done()
        guard Self.animates else { finish(); return }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.12; animator().alphaValue = 0 }, completionHandler: { MainActor.assumeIsolated { self.finish() } })
    }
    /// Dropping the content frees its views.
    private func finish() { orderOut(nil); contentView = nil }

    override func resignKey() { super.resignKey(); dismiss() }
    override func cancelOperation(_ sender: Any?) { dismiss() }
    override func performClose(_ sender: Any?) { dismiss() }
}
