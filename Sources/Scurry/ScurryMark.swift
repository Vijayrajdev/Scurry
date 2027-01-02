import ScurryCore
import AppKit
import ScurryCore
import SwiftUI

/// Scurry's mark: a mouse in two halves that meet along an S. The app icon is drawn by scripts/make-icon.swift.
struct ScurryMark: View {
    var body: some View { if let i = NSApp.applicationIconImage { Image(nsImage: i).resizable() } }

    /// For the menu bar, where macOS chooses the colour. Fainter while Scurry is paused.
    static func menuBar(isOn: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let g = NSGraphicsContext.current?.cgContext else { return false }
            g.setAlpha(isOn ? 1 : 0.45)
            g.beginTransparencyLayer(auxiliaryInfo: nil)
            let w: CGFloat = 11.5, h: CGFloat = 16.5, c: CGFloat = 9, bend = w * 0.3125
            g.addPath(CGPath(roundedRect: CGRect(x: c - w / 2, y: c - h / 2, width: w, height: h), cornerWidth: w / 2, cornerHeight: w / 2, transform: nil)); g.clip()
            // Two halves, each ending in the same S.
            for s: CGFloat in [1, -1] {
                let y = c + s * 0.95
                g.move(to: CGPoint(x: c - w, y: c + s * h)); g.addLine(to: CGPoint(x: c - w, y: y)); g.addLine(to: CGPoint(x: c - w / 2, y: y))
                g.addCurve(to: CGPoint(x: c, y: y), control1: CGPoint(x: c - w * 0.446, y: y - bend), control2: CGPoint(x: c - w * 0.161, y: y - bend))
                g.addCurve(to: CGPoint(x: c + w / 2, y: y), control1: CGPoint(x: c + w * 0.161, y: y + bend), control2: CGPoint(x: c + w * 0.446, y: y + bend))
                g.addLine(to: CGPoint(x: c + w, y: y)); g.addLine(to: CGPoint(x: c + w, y: c + s * h)); g.closePath(); g.fillPath()
            }
            g.setBlendMode(.clear)
            g.addPath(CGPath(roundedRect: CGRect(x: c - 0.8, y: c + 3.4, width: 1.6, height: 3.4), cornerWidth: 0.8, cornerHeight: 0.8, transform: nil)); g.fillPath()
            g.endTransparencyLayer()
            return true
        }
        image.isTemplate = true
        return image
    }
}
