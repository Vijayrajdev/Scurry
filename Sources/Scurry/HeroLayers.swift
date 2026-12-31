import AppKit
import SwiftUI

// The home page's motion runs in Core Animation. Letters and lights are drawn once, then the system
// moves the finished layers, so Scurry does no work per frame.

private func pop(_ keyPath: String, _ values: [Any], _ times: [NSNumber], _ duration: Double, delay: Double = 0) -> CAKeyframeAnimation {
    let a = CAKeyframeAnimation(keyPath: keyPath)
    a.values = values; a.keyTimes = times; a.duration = duration
    a.beginTime = CACurrentMediaTime() + delay
    a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: values.count - 1)
    a.fillMode = .backwards
    return a
}

/// Poster type whose letters flip up one after another, ripple with each burst and hop under the pointer.
struct PosterWord: NSViewRepresentable {
    var text: String, burst: Int, moves: Bool
    func makeNSView(context: Context) -> WordView { WordView(text: text, moves: moves) }
    func updateNSView(_ v: WordView, context: Context) { v.moves = moves; v.burst = burst }

    final class WordView: NSView {
        let text: String
        var moves: Bool
        var burst = 0 { didSet { if burst != oldValue, moves { letters.indices.forEach { hop($0, delay: Double($0) * 0.07) } } } }
        private var letters: [CALayer] = []
        private var drawnFor = CGSize.zero, entered = false, under: Int?

        init(text: String, moves: Bool) { self.text = text; self.moves = moves; super.init(frame: .zero); wantsLayer = true; layer?.masksToBounds = false }
        required init?(coder: NSCoder) { nil }
        override var isFlipped: Bool { true }
        /// Only watches the pointer. Clicks go to whatever is behind.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); drawnFor = .zero; needsLayout = true }

        override func layout() {
            super.layout()
            guard bounds.width > 0, bounds.size != drawnFor else { return }
            drawnFor = bounds.size
            draw()
            if !entered { entered = true; if moves { enter() } }
        }

        private func draw() {
            letters.forEach { $0.removeFromSuperlayer() }; letters = []
            func line(_ size: CGFloat) -> CTLine {
                CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .black, width: .compressed)]))
            }
            let ink = CTLineGetBoundsWithOptions(line(100), .useGlyphPathBounds)
            guard ink.width > 0 else { return }
            let size = 100 * min(bounds.width / ink.width, bounds.height * 0.62 / ink.height)
            let word = line(size), box = CTLineGetBoundsWithOptions(word, .useGlyphPathBounds), left = (bounds.width - box.width) / 2 - box.minX
            let scale = window?.backingScaleFactor ?? 2
            for run in CTLineGetGlyphRuns(word) as! [CTRun] {
                let n = CTRunGetGlyphCount(run); var glyphs = [CGGlyph](repeating: 0, count: n), at = [CGPoint](repeating: .zero, count: n)
                CTRunGetGlyphs(run, CFRange(), &glyphs); CTRunGetPositions(run, CFRange(), &at)
                let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
                for i in 0..<n {
                    guard let path = CTFontCreatePathForGlyph(font, glyphs[i], nil) else { continue }
                    let g = path.boundingBoxOfPath
                    let image = NSImage(size: g.size, flipped: false) { _ in
                        guard let c = NSGraphicsContext.current?.cgContext else { return false }
                        c.translateBy(x: -g.minX, y: -g.minY); c.addPath(path); c.clip()
                        let colors = [NSColor.white.cgColor, NSColor.white.withAlphaComponent(0.86).cgColor] as CFArray
                        c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: colors, locations: nil)!, start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY), options: [])
                        return true
                    }
                    let l = CALayer()
                    l.contents = image.layerContents(forContentsScale: scale); l.contentsScale = scale
                    l.anchorPoint = CGPoint(x: 0.5, y: 1)
                    l.bounds = CGRect(origin: .zero, size: g.size)
                    // Flipped view: y runs down from the top of the capitals.
                    l.position = CGPoint(x: left + at[i].x + g.midX, y: box.maxY - g.minY)
                    layer?.addSublayer(l); letters.append(l)
                }
            }
        }

        private func enter() {
            for (i, l) in letters.enumerated() {
                var flat = CATransform3DIdentity; flat.m34 = -1 / 900
                let down = CATransform3DTranslate(CATransform3DRotate(flat, 1.35, 1, 0, 0), 0, l.bounds.height * 0.3, 0)
                let over = CATransform3DRotate(flat, -0.16, 1, 0, 0)
                l.add(pop("transform", [down, over, CATransform3DIdentity], [0, 0.62, 1], 0.7, delay: Double(i) * 0.07), forKey: "enter")
                l.add(pop("opacity", [0, 1], [0, 1], 0.25, delay: Double(i) * 0.07), forKey: "fade")
            }
        }
        private func hop(_ i: Int, delay: Double = 0) {
            guard letters.indices.contains(i) else { return }
            let h = letters[i].bounds.height
            letters[i].add(pop("transform.translation.y", [0, -h * 0.075, h * 0.018, 0], [0, 0.36, 0.72, 1], 0.7, delay: delay), forKey: "hop")
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        }
        override func mouseMoved(with event: NSEvent) {
            let p = convert(event.locationInWindow, from: nil), now = letters.firstIndex { $0.frame.contains(p) }
            if now != under { under = now; if let now, moves { hop(now) } }
        }
        override func mouseExited(with event: NSEvent) { under = nil }
    }
}

/// A pulse of light that runs along some of the strands with each burst.
struct StrandLights: NSViewRepresentable {
    var burst: Int, sway: Double, scale: Double
    func makeNSView(context: Context) -> LightsView { LightsView() }
    func updateNSView(_ v: LightsView, context: Context) { v.sway = sway; v.scale = scale; v.needsLayout = true; v.burst = burst }

    final class LightsView: NSView {
        var sway = 0.0, scale = 1.0
        var burst = 0 { didSet { if burst != oldValue { run() } } }
        private let lights = [0, 3, 4, 6].map { ($0, CAShapeLayer()) }
        init() {
            super.init(frame: .zero); wantsLayer = true; layer?.masksToBounds = false
            for (_, l) in lights { l.fillColor = nil; l.strokeColor = .white; l.lineCap = .round; l.strokeEnd = 0; l.opacity = 0; layer?.addSublayer(l) }
        }
        required init?(coder: NSCoder) { nil }
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func layout() {
            super.layout()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for (i, l) in lights { l.path = Strand(index: i, sway: sway, scale: scale).path(in: bounds).cgPath; l.lineWidth = 4 * scale }
            CATransaction.commit()
        }
        private func run() {
            for (n, (_, l)) in lights.enumerated() {
                let d = Double(n) * 0.09
                l.add(pop("strokeStart", [0, 0.12, 1], [0, 0.3, 1], 1.1, delay: d), forKey: "tail")
                l.add(pop("strokeEnd", [0, 0.45, 1], [0, 0.35, 1], 1.1, delay: d), forKey: "head")
                l.add(pop("opacity", [0, 1, 1, 0], [0, 0.15, 0.7, 1], 1.1, delay: d), forKey: "glow")
            }
        }
    }
}

/// Makes its content crouch, dart forward and settle with each burst.
struct Darting<Content: View>: NSViewRepresentable {
    var burst: Int, scale: Double
    @ViewBuilder var content: Content
    func makeNSView(context: Context) -> DartView { DartView(content) }
    func updateNSView(_ v: DartView, context: Context) { v.host.rootView = content; v.scale = scale; v.burst = burst }

    final class DartView: NSView {
        let host: NSHostingView<Content>
        var scale = 1.0
        var burst = 0 { didSet { if burst != oldValue { dart() } } }
        init(_ content: Content) { host = NSHostingView(rootView: content); super.init(frame: .zero); wantsLayer = true; layer?.masksToBounds = false; host.sizingOptions = []; addSubview(host) }
        required init?(coder: NSCoder) { nil }
        override var isFlipped: Bool { true }
        override func layout() { super.layout(); host.frame = bounds }
        private func dart() {
            func pose(_ x: Double, _ y: Double, _ degrees: Double) -> CATransform3D {
                // Turns about the middle, wherever the layer's own anchor is.
                guard let layer else { return CATransform3DIdentity }
                let cx = bounds.width * (0.5 - layer.anchorPoint.x), cy = bounds.height * (0.5 - layer.anchorPoint.y)
                var t = CATransform3DMakeTranslation(x * scale + cx, y * scale + cy, 0)
                t = CATransform3DRotate(t, degrees * .pi / 180, 0, 0, 1)
                return CATransform3DTranslate(t, -cx, -cy, 0)
            }
            layer?.add(pop("transform", [pose(0, 0, 0), pose(18, 7, 7), pose(-48, -20, -13), pose(9, 4, 3), pose(-3, -1, -1), pose(0, 0, 0)], [0, 0.16, 0.42, 0.68, 0.86, 1], 1.25), forKey: "dart")
        }
    }
}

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
