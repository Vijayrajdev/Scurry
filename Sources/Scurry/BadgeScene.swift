import ScurryCore
import SceneKit
import ScurryCore
import SwiftUI

/// The author's name badge, on a lanyard in front of the wall. Drag it to swing it, click it to turn it over.
struct BadgeScene: NSViewRepresentable {
    var photo: NSImage?
    /// The part of the page the badge hangs in, from the left.
    var middle: CGFloat, width: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    func makeNSView(context: Context) -> BadgeView { BadgeView(photo: photo) }
    func updateNSView(_ v: BadgeView, context: Context) { v.still = still; v.place = (middle, width); v.badge.dress(dark: scheme == .dark) }
}

final class BadgeView: SCNView {
    let badge: BadgeModel
    var still = false
    var place: (middle: CGFloat, width: CGFloat) = (0, 0) { didSet { needsLayout = true } }
    private var entered = false, start: NSPoint?, pulled = false

    init(photo: NSImage?) {
        badge = BadgeModel(photo: photo); super.init(frame: .zero, options: nil)
        scene = badge.scene; pointOfView = badge.camera; antialiasingMode = .multisampling4X; rendersContinuously = false; autoenablesDefaultLighting = false
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window != nil, !entered { entered = true; if !still { badge.drop() } } }
    override func layout() { super.layout(); badge.fit(bounds.size, middle: place.middle, width: place.width) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    private func isOver(_ e: NSEvent) -> Bool { hitTest(convert(e.locationInWindow, from: nil), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue]).first.map { badge.owns($0.node) } ?? false }
    override func mouseMoved(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if !still { badge.tilt(x: p.x / max(bounds.width, 1) * 2 - 1, y: p.y / max(bounds.height, 1) * 2 - 1) }
        (isOver(e) ? NSCursor.openHand : .arrow).set()
    }
    override func mouseExited(with e: NSEvent) { NSCursor.arrow.set(); if !still { badge.tilt(x: 0, y: 0) } }
    override func mouseDown(with e: NSEvent) { start = isOver(e) ? e.locationInWindow : nil; pulled = false }
    override func mouseDragged(with e: NSEvent) {
        guard let start else { return }
        let d = e.locationInWindow.x - start.x
        if abs(d) > 4 { pulled = true }
        if pulled, !still { NSCursor.closedHand.set(); badge.pull(d / max(bounds.height, 1)) }
    }
    override func mouseUp(with e: NSEvent) {
        guard start != nil else { return }
        start = nil
        if pulled { badge.letGo() } else { badge.turn(moves: !still) }
    }
}

@MainActor final class BadgeModel {
    let scene = SCNScene(), camera = SCNNode()
    /// Where the lanyard hangs from, above the window.
    private let hook = SCNNode(), card = SCNNode()
    private let front = SCNMaterial(), back = SCNMaterial(), edge = SCNMaterial(), strap = SCNMaterial(), metal = SCNMaterial(), wall = SCNMaterial(), slat = SCNMaterial(), glow = SCNMaterial()
    private let sun = SCNLight()
    private var turned = false, lean = (x: 0.0, y: 0.0), pulledTo = 0.0, dressed: Bool?
    private static let high = 78.0

    init(photo: NSImage?) {
        for (m, rough, shine) in [(front, 0.32, 0.0), (back, 0.32, 0), (edge, 0.3, 0), (strap, 0.75, 0), (metal, 0.25, 0.9), (wall, 0.95, 0), (slat, 0.8, 0)] { m.lightingModel = .physicallyBased; m.roughness.contents = rough; m.metalness.contents = shine }
        scene.lightingEnvironment.contents = DeskModel.studio
        let w = SCNNode(geometry: SCNPlane(width: 900, height: 500)); w.geometry?.materials = [wall]; w.position.z = -16; scene.rootNode.addChildNode(w)
        let slats = SCNNode()
        for i in -5...5 { let b = SCNBox(width: 4.2, height: 300, length: 1, chamferRadius: 0.3); b.materials = [slat]; let n = SCNNode(geometry: b); n.position.x = Double(i) * 5.2; slats.addChildNode(n) }
        let panel = slats.flattenedClone(); panel.castsShadow = false; panel.position.z = -15.3; scene.rootNode.addChildNode(panel)
        glow.lightingModel = .constant; glow.diffuse.contents = NSColor.black; glow.emission.contents = DeskModel.halo; glow.blendMode = .add; glow.writesToDepthBuffer = false
        let g = SCNNode(geometry: SCNPlane(width: 130, height: 130)); g.geometry?.materials = [glow]; g.position.z = -14.5; g.renderingOrder = 5; scene.rootNode.addChildNode(g)

        hook.position.y = Self.high; scene.rootNode.addChildNode(hook)
        card.position.y = -Self.high; hook.addChildNode(card)
        edge.diffuse.contents = NSColor(srgbRed: 0.94, green: 0, blue: 0.85, alpha: 1)
        front.diffuse.contents = Self.frontPicture(photo); back.diffuse.contents = Self.backPicture
        card.addChildNode(slab3D(34, 48, 0.9, radius: 3, edge: 0.25, edge))
        for (m, z, y) in [(front, 0.47, 0.0), (back, -0.47, Double.pi)] {
            let p = SCNPlane(width: 33.2, height: 47.2); p.cornerRadius = 2.7; p.cornerSegmentCount = 20; p.materials = [m]; m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 8
            let n = SCNNode(geometry: p); n.position.z = z; n.eulerAngles.y = y; card.addChildNode(n)
        }
        metal.diffuse.contents = NSColor(srgbRed: 0.85, green: 0.82, blue: 0.92, alpha: 1)
        let clip = slab3D(3.4, 5, 0.8, radius: 1, edge: 0.25, metal); clip.position = SCNVector3(0, 24.6, 0.3); card.addChildNode(clip)
        let ring = SCNTorus(ringRadius: 2.3, pipeRadius: 0.38); ring.materials = [metal]; let r = SCNNode(geometry: ring); r.eulerAngles.x = .pi / 2; r.position = SCNVector3(0, -Self.high + 29, 0.3); hook.addChildNode(r)
        strap.diffuse.contents = Self.strapPicture; strap.diffuse.wrapT = .repeat; strap.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(1, 3, 1), SCNMatrix4MakeTranslation(0, 0.3, 0))
        let tape = SCNBox(width: 4.4, height: 90, length: 0.35, chamferRadius: 0.1); tape.materials = [strap]; let t = SCNNode(geometry: tape); t.position = SCNVector3(0, -Self.high + 31.2 + 45, 0.3); hook.addChildNode(t)

        sun.type = .directional; sun.castsShadow = true; sun.shadowMode = .forward; sun.shadowRadius = 14; sun.shadowSampleCount = 32; sun.shadowMapSize = CGSize(width: 2048, height: 2048); sun.automaticallyAdjustsShadowProjection = true
        let s = SCNNode(); s.light = sun; s.position = SCNVector3(-36, 50, 80); s.look(at: SCNVector3(0, 0, 0)); scene.rootNode.addChildNode(s)
        let lens = SCNCamera(); lens.fieldOfView = 16; lens.zNear = 10; lens.zFar = 900; camera.camera = lens; scene.rootNode.addChildNode(camera)
    }
    func owns(_ n: SCNNode) -> Bool { var n: SCNNode? = n; while let now = n { if now === card { return true }; n = now.parent }; return false }

    func dress(dark: Bool) {
        guard dark != dressed else { return }; dressed = dark
        func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
        wall.diffuse.contents = dark ? c(0.25, 0.02, 0.52) : c(0.99, 0.98, 1); slat.diffuse.contents = dark ? c(0.21, 0.01, 0.46) : c(0.97, 0.95, 1)
        glow.transparency = dark ? 0.9 : 0.1; scene.lightingEnvironment.intensity = dark ? 0.85 : 1.1
        sun.intensity = dark ? 560 : 640; sun.shadowColor = NSColor(srgbRed: 0.08, green: 0, blue: 0.2, alpha: dark ? 0.6 : 0.3)
    }

    private func move(_ seconds: Double, _ curve: CAMediaTimingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1), _ change: () -> Void) {
        SCNTransaction.begin(); SCNTransaction.animationDuration = seconds; SCNTransaction.animationTimingFunction = curve; change(); SCNTransaction.commit()
    }
    /// The badge in its own part of the page, as tall as fits.
    func fit(_ size: CGSize, middle: CGFloat, width: CGFloat) {
        guard size.height > 0, width > 0 else { return }
        let unit = min((size.height - 110) / 62, width / 38), half = tan(8 * Double.pi / 180)
        move(0) { camera.position = SCNVector3((size.width / 2 - middle) / unit, 4.5, size.height / unit / 2 / half) }
    }
    func tilt(x: Double, y: Double) { lean = (x, y); move(0.5) { settle() } }
    private func settle() { card.eulerAngles = SCNVector3(-lean.y * 0.16, lean.x * 0.32 + (turned ? .pi : 0), 0) }
    func turn(moves: Bool) {
        turned.toggle()
        move(moves ? 1.0 : 0, CAMediaTimingFunction(controlPoints: 0.3, 1.25, 0.4, 1)) { settle() }
        if moves { swing(0.05) }
    }
    func pull(_ d: Double) { pulledTo = max(-0.5, min(0.5, d * 0.9)); hook.removeAnimation(forKey: "swing"); move(0.08) { hook.eulerAngles.z = pulledTo } }
    func letGo() { swing(pulledTo) }
    /// Swings from an angle, a little less each time, until it hangs still.
    private func swing(_ angle: Double) {
        let a = CAKeyframeAnimation(keyPath: "eulerAngles.z"), seconds = 3.6, n = 120
        a.values = (0...n).map { i in let t = Double(i) / Double(n) * seconds; return angle * exp(-t * 1.3) * cos(t * 5.2) * (1 - t / seconds) }
        a.duration = seconds; hook.addAnimation(a, forKey: "swing"); move(0) { hook.eulerAngles.z = 0 }
    }
    /// It comes down from above and swings to a stop.
    func drop() {
        move(0) { hook.position.y = Self.high + 90; card.eulerAngles.y = 2.4 }
        DispatchQueue.main.async { MainActor.assumeIsolated {
            self.move(0.9, CAMediaTimingFunction(controlPoints: 0.2, 1.15, 0.35, 1)) { self.hook.position.y = Self.high }
            self.move(1.5) { self.settle() }; self.swing(0.16)
        } }
    }

    // MARK: Pictures

    private static let ink = NSColor(srgbRed: 0.21, green: 0, blue: 0.435, alpha: 1)
    /// Words in the middle, as wide as `wide` if that's given.
    private static func words(_ text: String, _ font: NSFont, _ color: NSColor, y: CGFloat, wide: CGFloat? = nil) {
        var font = font; func line() -> NSAttributedString { NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]) }
        if let wide { font = NSFont(descriptor: font.fontDescriptor, size: font.pointSize * wide / line().size().width) ?? font }
        let l = line(), box = CTLineGetBoundsWithOptions(CTLineCreateWithAttributedString(l), .useGlyphPathBounds)
        let c = NSGraphicsContext.current!.cgContext; c.textPosition = CGPoint(x: 498 - box.midX, y: y); CTLineDraw(CTLineCreateWithAttributedString(l), c)
    }
    private static func poster(_ size: CGFloat) -> NSFont { .systemFont(ofSize: size, weight: .black, width: .compressed) }
    private static func frontPicture(_ photo: NSImage?) -> NSImage {
        DeskModel.draw(996, 1416) { c in
            DeskModel.fade(c, DeskModel.rgb(0.93, 0.88, 1), DeskModel.rgb(1, 1, 1), .zero, CGPoint(x: 0, y: 900))
            let r = CGRect(x: 66, y: 448, width: 864, height: 830)
            c.saveGState(); c.addPath(CGPath(roundedRect: r, cornerWidth: 54, cornerHeight: 54, transform: nil)); c.clip()
            if let photo { let k = max(r.width, r.height); photo.draw(in: NSRect(x: r.midX - k / 2, y: r.minY, width: k, height: k)) } else { c.setFillColor(ink.cgColor); c.fill(r) }
            c.restoreGState()
            words("VIJAY RAJ", poster(200), ink, y: 226, wide: 864)
            c.setFillColor(DeskModel.rgb(0.81, 0, 0.73)); c.fill(CGRect(x: 0, y: 0, width: 996, height: 152))
            words("Maker of Scurry", .systemFont(ofSize: 62, weight: .bold), .white, y: 54)
        }
    }
    private static var backPicture: NSImage { DeskModel.once("backPicture") { DeskModel.draw(996, 1416) { c in
        DeskModel.silk(996, 1416).draw(in: NSRect(x: 0, y: 0, width: 996, height: 1416))
        words("SCURRY", poster(300), .white, y: 620, wide: 760)
        words("Free and open source", .systemFont(ofSize: 58, weight: .semibold), .white, y: 480)
        words("From Chennai", .systemFont(ofSize: 46, weight: .medium), NSColor.white.withAlphaComponent(0.8), y: 400)
    } } }
    private static var strapPicture: NSImage { DeskModel.once("strapPicture") { DeskModel.draw(128, 860) { c in
        c.setFillColor(DeskModel.rgb(0.86, 0, 0.77)); c.fill(CGRect(x: 0, y: 0, width: 128, height: 860))
        c.translateBy(x: 64, y: 430); c.rotate(by: .pi / 2)
        let l = CTLineCreateWithAttributedString(NSAttributedString(string: "SCURRY", attributes: [.font: poster(92), .foregroundColor: NSColor.white])), b = CTLineGetBoundsWithOptions(l, .useGlyphPathBounds)
        c.textPosition = CGPoint(x: -b.midX, y: -b.midY); CTLineDraw(l, c)
    } } }
}
