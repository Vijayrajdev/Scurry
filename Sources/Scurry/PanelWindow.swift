import ScurryCore
import AppKit
import ScurryCore
import SwiftUI

/// The window behind the menu bar panel. NSPopover draws a gray frame of its own that can show at the
/// edges, so Scurry uses a plain window and draws all of it.
final class PanelWindow: NSPanel {
    /// Clear space around the panel for its shadow. The system's own shadow adds a light outline.
    static let shadowRoom: CGFloat = 28
    private var onClose: (() -> Void)?
    private var outsideClicks: Any?
    private static var animates: Bool { !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init<Content: View>(width: CGFloat, content: Content, onClose: @escaping () -> Void) {
        self.onClose = onClose
        super.init(contentRect: NSRect(x: 0, y: 0, width: width + Self.shadowRoom * 2, height: 400), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        level = .popUpMenu; hidesOnDeactivate = false; animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let host = NSHostingView(rootView: content.fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { [weak self] h in self?.fit(h) }
            .modifier(PanelGlass(shape: shape))
            .padding(Self.shadowRoom).frame(maxHeight: .infinity, alignment: .top))
        host.sizingOptions = []; host.safeAreaRegions = []
        setContentSize(NSSize(width: width + Self.shadowRoom * 2, height: NSHostingView(rootView: content.fixedSize(horizontal: false, vertical: true)).fittingSize.height + Self.shadowRoom * 2))
        contentView = host
    }
    override var canBecomeKey: Bool { true }

    /// Grows and shrinks with its content, and keeps its top edge under the menu bar.
    private func fit(_ height: CGFloat) {
        let h = height + Self.shadowRoom * 2
        guard abs(h - frame.height) > 0.5 else { return }
        setFrame(NSRect(x: frame.minX, y: frame.maxY - h, width: frame.width, height: h), display: true)
    }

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

/// Liquid Glass with Scurry's colour in it, so words stay easy to read over anything.
private struct PanelGlass: ViewModifier {
    var shape: RoundedRectangle
    @Environment(\.accessibilityReduceTransparency) private var isOpaque
    func body(content: Content) -> some View {
        if #available(macOS 26, *), !isOpaque {
            content.background { Backdrop(reach: 0.9).opacity(0.6).clipShape(shape) }.glassEffect(.regular.tint(Theme.base.opacity(0.5)), in: shape)
        } else {
            content.background { Backdrop(reach: 0.9).clipShape(shape).shadow(color: .black.opacity(0.35), radius: 12, y: 5) }
        }
    }
}
