import AppKit
import ScurryCore
import SwiftUI

extension NSScreen {
    /// The picture a display shows, which for a mirrored one belongs to another display.
    static func showing(_ d: CGDirectDisplayID) -> NSScreen? {
        let source = CGDisplayMirrorsDisplay(d), shown = source == kCGNullDirectDisplay ? d : source
        return screens.first { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID == shown }
    }
    static var underPointer: NSScreen? { let p = NSEvent.mouseLocation; return screens.first { NSMouseInRect(p, $0.frame, false) } }
    var display: CGDirectDisplayID? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
}

/// Windows that lie over a whole screen. They belong to Scurry, so if it quits or crashes, macOS takes them away
/// and the picture is back. That's why Scurry dims with these and never changes the Mac's colour tables.
@MainActor final class ScreenCovers {
    enum Kind: Hashable { case dim, black, light }
    private struct Spot: Hashable { var display: CGDirectDisplayID, kind: Kind }
    private var panels: [Spot: NSPanel] = [:]
    /// A black screen was clicked.
    var onClick: ((CGDirectDisplayID) -> Void)?

    func has(_ k: Kind, _ d: CGDirectDisplayID) -> Bool { panels[Spot(display: d, kind: k)] != nil }
    func displays(_ k: Kind) -> [CGDirectDisplayID] { panels.keys.filter { $0.kind == k }.map(\.display) }

    /// `amount` is how dark, from 0 to 1. 0 takes it away.
    func dim(_ d: CGDirectDisplayID, _ amount: Double) {
        guard amount > 0.005 else { hide(.dim, d); return }
        let p = panel(.dim, d) { let v = NSView(); v.wantsLayer = true; v.layer?.backgroundColor = .black; return v }
        p?.alphaValue = min(amount, Dimming.most)
    }
    func black(_ d: CGDirectDisplayID) {
        let p = panel(.black, d) { [weak self] in ClickView { self?.onClick?(d) } }
        p?.ignoresMouseEvents = false; p?.backgroundColor = .black; p?.isOpaque = true
    }
    func light(_ d: CGDirectDisplayID, warmth: Double) {
        hide(.light, d)
        _ = panel(.light, d) { NSHostingView(rootView: FaceLight(warmth: warmth)) }
    }
    func hide(_ k: Kind, _ d: CGDirectDisplayID) { panels.removeValue(forKey: Spot(display: d, kind: k))?.orderOut(nil) }
    func hideAll() { panels.values.forEach { $0.orderOut(nil) }; panels = [:] }

    /// Screens moved, changed size or went away.
    func refit() {
        for (spot, p) in panels { if let s = NSScreen.showing(spot.display) { p.setFrame(s.frame, display: true) } else { hide(spot.kind, spot.display) } }
        // With nowhere left to see anything, bring one back.
        let black = Set(displays(.black))
        if !black.isEmpty, NSScreen.screens.allSatisfy({ $0.display.map(black.contains) ?? false }) { black.forEach { hide(.black, $0) } }
    }

    private func panel(_ k: Kind, _ d: CGDirectDisplayID, _ content: () -> NSView) -> NSPanel? {
        if let p = panels[Spot(display: d, kind: k)] { return p }
        guard let screen = NSScreen.showing(d) else { return nil }
        let p = Self.make(screen.frame, content())
        p.level = k == .light ? .floating : .screenSaver
        // Screenshots and calls should show the picture as it is.
        if k == .dim { p.sharingType = .none }
        p.orderFrontRegardless()
        panels[Spot(display: d, kind: k)] = p
        return p
    }
    static func make(_ frame: CGRect, _ content: NSView) -> NSPanel {
        let p = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.isReleasedWhenClosed = false
        p.ignoresMouseEvents = true; p.hidesOnDeactivate = false; p.animationBehavior = .none
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = content
        p.setFrame(frame, display: true)
        return p
    }
    private final class ClickView: NSView {
        let click: () -> Void
        init(_ click: @escaping () -> Void) { self.click = click; super.init(frame: .zero) }
        required init?(coder: NSCoder) { nil }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { click() }
    }
}

/// A bright frame around the screen. The middle stays free, and clicks go through.
private struct FaceLight: View {
    var warmth: Double
    var body: some View {
        GeometryReader { g in
            let edge = min(g.size.width, g.size.height) * 0.2
            Rectangle().fill(Color(red: 1, green: 1 - 0.16 * warmth, blue: 1 - 0.42 * warmth))
                .mask { ZStack { Rectangle(); RoundedRectangle(cornerRadius: edge * 0.4, style: .continuous).padding(edge).blendMode(.destinationOut) }.compositingGroup() }
        }
    }
}

extension Double {
    /// "45%"
    var percent: String { formatted(.percent.precision(.fractionLength(0))) }
}
