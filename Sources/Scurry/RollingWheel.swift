import ScurryCore
import AppKit
import ScurryCore
import SwiftUI

/// The ridged wheel. It rolls on when `turns` grows.
struct RollingWheel: NSViewRepresentable {
    var turns: Double
    func makeNSView(context: Context) -> WheelView { WheelView(turns) }
    func updateNSView(_ v: WheelView, context: Context) { v.turns = turns }

    final class WheelView: NSView {
        private let ridges = CAShapeLayer()
        var turns: Double { didSet { if turns != oldValue { roll(from: oldValue) } } }
        init(_ turns: Double) {
            self.turns = turns; super.init(frame: .zero); wantsLayer = true
            ridges.strokeColor = NSColor.white.withAlphaComponent(0.55).cgColor; ridges.lineWidth = 1.5; ridges.fillColor = nil
            layer?.addSublayer(ridges)
        }
        required init?(coder: NSCoder) { nil }
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func layout() { super.layout(); ridges.path = path(turns) }
        private func path(_ t: Double) -> CGPath { WheelRidges(phase: t).path(in: bounds).cgPath }
        private func roll(from old: Double) {
            CATransaction.begin(); CATransaction.setDisableActions(true); ridges.path = path(turns); CATransaction.commit()
            let a = CAKeyframeAnimation(keyPath: "path")
            // Slows down like a real wheel. Close steps, because ridges wrap round from bottom to top.
            a.values = (0...60).map { i in let x = 1 - Double(i) / 60; return path(old + (turns - old) * (1 - x * x * x)) }
            a.calculationMode = .discrete; a.duration = 1
            ridges.add(a, forKey: "roll")
        }
    }
}
