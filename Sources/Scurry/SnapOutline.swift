import ScurryCore
import AppKit
import ScurryCore
import SwiftUI

/// A faint outline of where a window will land. Clicks go straight through it.
@MainActor final class SnapOutline {
    private var panel: NSPanel?

    /// `frame` is in Accessibility coordinates. nil hides it.
    func show(_ frame: CGRect?) {
        guard let frame, let primary = NSScreen.screens.first else { hide(); return }
        let to = CGRect(x: frame.minX, y: primary.frame.height - frame.maxY, width: frame.width, height: frame.height)
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if panel == nil {
            let p = NSPanel(contentRect: to, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
            p.ignoresMouseEvents = true; p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
            p.contentView = NSHostingView(rootView: Outline())
            p.alphaValue = 0
            p.orderFrontRegardless()
            panel = p
        }
        NSAnimationContext.runAnimationGroup { c in
            c.duration = still ? 0 : 0.18
            c.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel?.animator().setFrame(to, display: true)
            panel?.animator().alphaValue = 1
        }
    }
    private func hide() {
        guard let p = panel else { return }
        panel = nil
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.15; p.animator().alphaValue = 0 }, completionHandler: { MainActor.assumeIsolated { p.orderOut(nil) } })
    }

    private struct Outline: View {
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            shape.fill(Theme.accent.opacity(0.16)).overlay(shape.strokeBorder(Theme.accent.opacity(0.85), lineWidth: 3)).padding(4)
        }
    }
}
