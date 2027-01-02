import SceneKit
import ScurryCore
import SwiftUI

/// The home page's room, in real 3D: a Mac plugged in to a monitor, with a keyboard and a mouse. Point at one, or choose it.
/// Each thing shows what Scurry does to it. The scene is drawn only while something moves, never in between.
struct DeskScene: NSViewRepresentable {
    var changed: Set<Key>, hasSideButtons: Bool, pointed: Page.Area?
    /// How much of the top and bottom is covered by words.
    var top: CGFloat, bottom: CGFloat
    var onPoint: (Page.Area?) -> Void, onSelect: (Page.Area) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still

    func makeNSView(context: Context) -> DeskView {
        let v = DeskView.kept ?? DeskView()
        DeskView.kept = v
        return v
    }
    func updateNSView(_ v: DeskView, context: Context) {
        v.covered = (top, bottom); v.onPoint = onPoint; v.onSelect = onSelect; v.still = still
        v.desk.dress(dark: scheme == .dark, changed: changed, sideButtons: hasSideButtons)
        v.pointed = pointed
    }
    /// It may already be back in the window by now.
    static func dismantleNSView(_ v: DeskView, coordinator: ()) { if v.window == nil { v.stop() } }
}

final class DeskView: SCNView {
    let desk = DeskModel()
    var still = false
    var covered: (top: CGFloat, bottom: CGFloat) = (0, 0) { didSet { needsLayout = true } }
    var onPoint: (Page.Area?) -> Void = { _ in }, onSelect: (Page.Area) -> Void = { _ in }
    var pointed: Page.Area? { didSet { if pointed != oldValue { desk.lift(pointed, moves: !still); if let pointed, !still { desk.show(pointed) } } } }
    /// Kept for a moment after leaving Home, so coming back shows the room at once. Then its memory is given back.
    static var kept: DeskView?
    /// The room wakes up only the first time in each window.
    private static var entered = false
    private var leaving: Task<Void, Never>?, timer: Timer?, turn = 0, quietUntil = Date.distantPast

    init() {
        super.init(frame: .zero, options: nil)
        scene = desk.scene; pointOfView = desk.camera
        antialiasingMode = .multisampling4X; preferredFramesPerSecond = 60
        rendersContinuously = false; allowsCameraControl = false; autoenablesDefaultLighting = false
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return stop() }
        leaving?.cancel()
        if !Self.entered { Self.entered = true; if !still { desk.enter() } }
        quietUntil = Date().addingTimeInterval(3)
        timer?.invalidate()
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.idle() } }
        t.tolerance = 1; RunLoop.main.add(t, forMode: .common); timer = t
    }
    func stop() {
        timer?.invalidate(); timer = nil
        leaving?.cancel()
        leaving = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(20))) != nil, let self, window == nil, Self.kept === self else { return }
            Self.kept = nil; DeskModel.forgetPictures(); Memory.giveBack()
        }
    }
    /// For when the window closes.
    static func forget() { kept?.leaving?.cancel(); kept = nil; entered = false; DeskModel.forgetPictures(); Memory.giveBack() }

    /// Now and then, one thing on the desk shows what it can do. Only while you're looking at this window.
    private func idle() {
        guard !still, pointed == nil, let window, window.isKeyWindow, window.occlusionState.contains(.visible), Date() > quietUntil else { return }
        desk.show([.mouse, .keyboard, .trackpad, .displays][turn % 4]); turn += 1
    }

    /// Keeps the whole desk in view, whatever shape the page is.
    override func layout() { super.layout(); if bounds.height > 0 { desk.fit(bounds.size, top: covered.top, bottom: covered.bottom) } }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    private func area(_ place: NSPoint) -> Page.Area? {
        let hits = hitTest(convert(place, from: nil), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue, .categoryBitMask: DeskModel.solid])
        var node = hits.first?.node
        while let n = node { if let a = desk.area(n) { return a }; node = n.parent }
        return nil
    }
    private var lastLook = 0.0, looksAgain = false
    /// A mouse can report a thousand times a second. Looking 30 times is enough, and the last place always counts.
    override func mouseMoved(with event: NSEvent) {
        let wait = lastLook + 1 / 30 - event.timestamp
        guard wait > 0 else { lastLook = event.timestamp; return follow(event.locationInWindow) }
        guard !looksAgain else { return }
        looksAgain = true
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in MainActor.assumeIsolated { self?.lookAgain() } }
    }
    private func lookAgain() {
        looksAgain = false
        guard let window, window.isKeyWindow else { return }
        let place = window.mouseLocationOutsideOfEventStream
        guard bounds.contains(convert(place, from: nil)) else { return }
        lastLook = ProcessInfo.processInfo.systemUptime; follow(place)
    }
    private func follow(_ place: NSPoint) {
        let p = convert(place, from: nil), a = area(place)
        if !still { desk.look(x: p.x / max(bounds.width, 1) * 2 - 1, y: p.y / max(bounds.height, 1) * 2 - 1) }
        if a != pointed { onPoint(a) }
        (a == nil ? NSCursor.arrow : .pointingHand).set()
    }
    override func mouseExited(with event: NSEvent) { onPoint(nil); NSCursor.arrow.set(); if !still { desk.look(x: 0, y: 0) } }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if let a = area(event.locationInWindow) { onSelect(a) } }
    override func scrollWheel(with event: NSEvent) { nextResponder?.scrollWheel(with: event) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The models, lights and movements. One unit is about a centimetre.
@MainActor final class DeskModel {
    static let solid = 2
    let scene = SCNScene(), camera = SCNNode()
    private let eye = SCNNode(), monitor = SCNNode(), laptop = SCNNode(), lid = SCNNode(), finger = SCNNode(), keyboard = SCNNode(), mouse = SCNNode()
    private let screen = SCNMaterial(), shell = SCNMaterial(), cap = SCNMaterial(), hot = SCNMaterial(), mouseSkin = SCNMaterial(), wheelSkin = SCNMaterial(), pageSkin = SCNMaterial(), photoSkin = SCNMaterial(), frame = SCNMaterial()
    private let wall = SCNMaterial(), slat = SCNMaterial(), top = SCNMaterial(), pad = SCNMaterial(), fingertip = SCNMaterial(), mat = SCNMaterial(), leaf = SCNMaterial(), shade = SCNMaterial(), glow = SCNMaterial(), cable = SCNMaterial(), laptopScreen = SCNMaterial(), laptopKeys = SCNMaterial(), books = [SCNMaterial(), SCNMaterial(), SCNMaterial()]
    private var letters: [SCNNode] = []
    private let word = SCNMaterial(), wordSide = SCNMaterial()
    private let sun = SCNLight(), bulb = SCNLight()
    private let page = SCNNode(), photo = SCNNode(), wheel = SCNNode(), sides = SCNNode()
    private var keys: [(key: Key, body: SCNNode, legend: SCNMaterial, text: String)] = []
    private var shadows: [Page.Area: SCNMaterial] = [:]
    private var swapped = false, scrolled = 0.0, dressed: String?
    private static let magenta = NSColor(srgbRed: 0.94, green: 0, blue: 0.85, alpha: 1)
    private static let centre = SCNVector3(0, 28, 8)

    init() {
        buildRoom(); buildMonitor(); buildLaptop(); buildKeyboard(); buildMouse(); buildLights()
        eye.position = Self.centre; scene.rootNode.addChildNode(eye)
        let lens = SCNCamera(); lens.fieldOfView = 16; lens.zNear = 10; lens.zFar = 900; camera.camera = lens
        camera.position = SCNVector3(0, 0, 150); eye.addChildNode(camera); look(x: 0, y: 0, duration: 0)
    }

    func area(_ n: SCNNode) -> Page.Area? { n === laptop ? .trackpad : n === monitor ? .displays : n === keyboard ? .keyboard : n === mouse ? .mouse : nil }
    private func node(_ a: Page.Area) -> SCNNode? { a == .displays ? monitor : a == .keyboard ? keyboard : a == .mouse ? mouse : nil }

    // MARK: Building

    private func metal(_ m: SCNMaterial, rough: CGFloat, metal: CGFloat = 0) { m.lightingModel = .physicallyBased; m.roughness.contents = rough; m.metalness.contents = metal }
    private func slab(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, radius: CGFloat, edge: CGFloat, _ m: SCNMaterial) -> SCNNode {
        let n = slab3D(w, h, d, radius: radius, edge: edge, m); n.categoryBitMask = Self.solid | 1; return n
    }
    /// A soft shadow where something stands. It turns magenta under the thing you point at.
    private func shadow(_ a: Page.Area, _ w: CGFloat, _ d: CGFloat, at p: SCNVector3) {
        let m = SCNMaterial(); m.lightingModel = .constant; m.writesToDepthBuffer = false; m.blendMode = .alpha; m.isDoubleSided = true
        m.diffuse.contents = NSColor.black; m.transparent.contents = Self.blob; m.transparencyMode = .aOne
        let n = SCNNode(geometry: SCNPlane(width: w, height: d)); n.geometry?.materials = [m]; n.eulerAngles.x = -.pi / 2; n.position = p; n.renderingOrder = -10
        scene.rootNode.addChildNode(n); shadows[a] = m
    }
    private static var blob: NSImage { once("blob") { NSImage(size: NSSize(width: 256, height: 256), flipped: false) { _ in
        let c = NSGraphicsContext.current!.cgContext
        let stops: [CGFloat] = [0, 0.2, 0.4, 0.6, 0.8, 1]
        let colors = stops.map { NSColor.white.withAlphaComponent(pow(1 - $0, 1.6)).cgColor } as CFArray
        c.drawRadialGradient(CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: stops)!, startCenter: .init(x: 128, y: 128), startRadius: 0, endCenter: .init(x: 128, y: 128), endRadius: 128, options: [])
        return true
    } } }

    private func buildMonitor() {
        metal(shell, rough: 0.36, metal: 0.55); metal(frame, rough: 0.25)
        let head = SCNNode(); head.position.y = 22; head.eulerAngles.x = -0.2; monitor.addChildNode(head)
        head.addChildNode(slab(64, 37.4, 2, radius: 2.6, edge: 0.5, shell))
        let glass = slab(62.4, 35.8, 0.1, radius: 1.9, edge: 0, frame); glass.position.z = 1.03; head.addChildNode(glass)
        let w = 60.6, h = 34.0
        let path = NSBezierPath(roundedRect: NSRect(x: -w / 2, y: -h / 2, width: w, height: h), xRadius: 1.1, yRadius: 1.1); path.flatness = 0.02
        let g = SCNShape(path: path, extrusionDepth: 0.01)
        metal(screen, rough: 0.22); screen.diffuse.contents = NSColor.black; screen.emission.contents = Self.wallpaper
        g.materials = [screen]; let s = SCNNode(geometry: g); s.position.z = 1.1; s.categoryBitMask = Self.solid | 1; head.addChildNode(s)

        page.addChildNode(window(pageSkin, Self.pagePicture, repeats: true)); photo.addChildNode(window(photoSkin, Self.photoPicture, repeats: false))
        page.position = SCNVector3(-14.4, -0.2, 3.4); photo.position = SCNVector3(14.4, -0.2, 3.4)
        head.addChildNode(page); head.addChildNode(photo)

        let neck = slab(13, 16, 0.9, radius: 0.6, edge: 0.3, shell); neck.position = SCNVector3(0, 8, -2.2); monitor.addChildNode(neck)
        let foot = slab(20, 13, 0.8, radius: 1.6, edge: 0.3, shell); foot.eulerAngles.x = -.pi / 2; foot.position = SCNVector3(0, 0.4, 1); monitor.addChildNode(foot)
        monitor.position = SCNVector3(0, 0, -11); scene.rootNode.addChildNode(monitor)
        shadow(.displays, 62, 30, at: SCNVector3(0, 0.03, -9))
    }
    /// A small window that floats just in front of the screen.
    private func window(_ skin: SCNMaterial, _ picture: NSImage, repeats: Bool) -> SCNNode {
        let n = SCNNode(), w = 26.4, h = 27.0, bar = 2.6
        let edge = SCNMaterial(); edge.lightingModel = .constant; edge.diffuse.contents = NSColor(srgbRed: 0.97, green: 0.94, blue: 1, alpha: 1)
        n.addChildNode(slab(w, h, 0.3, radius: 1.2, edge: 0, edge))
        skin.lightingModel = .constant; skin.diffuse.contents = picture; skin.diffuse.wrapT = repeats ? .repeat : .clamp; skin.diffuse.mipFilter = .linear; skin.diffuse.maxAnisotropy = 8
        if repeats { skin.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 0.5, 1) }
        let p = SCNPlane(width: w - 1.6, height: h - bar - 0.8); p.cornerRadius = 0.7; p.materials = [skin]
        let inside = SCNNode(geometry: p); inside.position = SCNVector3(0, -(bar - 0.8) / 2, 0.2); inside.categoryBitMask = Self.solid | 1; n.addChildNode(inside)
        for i in 0..<3 {
            let m = SCNMaterial(); m.lightingModel = .constant; m.diffuse.contents = i == 0 ? Self.magenta : NSColor(srgbRed: 0.21, green: 0, blue: 0.44, alpha: i == 1 ? 0.55 : 0.28)
            let d = SCNPlane(width: 0.9, height: 0.9); d.cornerRadius = 0.45; d.materials = [m]
            let dot = SCNNode(geometry: d); dot.position = SCNVector3(-w / 2 + 1.5 + Double(i) * 1.4, h / 2 - bar / 2, 0.2); n.addChildNode(dot)
        }
        return n
    }

    private func buildKeyboard() {
        metal(cap, rough: 0.5); metal(hot, rough: 0.35); hot.diffuse.contents = Self.magenta; hot.emission.contents = NSColor(srgbRed: 0.35, green: 0, blue: 0.3, alpha: 1)
        typealias Cap = (key: Key?, text: String, width: Double)
        let marks: [Character: UInt64] = ["`": 0x35, "-": 0x2D, "=": 0x2E, "[": 0x2F, "]": 0x30, "\\": 0x31, ";": 0x33, "'": 0x34, ",": 0x36, ".": 0x37, "/": 0x38]
        func row(_ s: String) -> [Cap] { s.map { c in
            if let k = marks[c] { return (Key(k), String(c), 1) }
            if let n = c.wholeNumberValue { return (Key(UInt64(n == 0 ? 0x27 : 0x1D + n)), String(c), 1) }
            return (Key(UInt64(c.asciiValue! - 97) + 4), c.uppercased(), 1)
        } }
        func one(_ key: Key?, _ text: String, _ width: Double) -> [Cap] { [(key, text, width)] }
        // Every row is 15 keys wide.
        var rows: [[Cap]] = []
        rows.append(one(.escape, "esc", 1.5) + (1...12).map { (Key.f($0), "F\($0)", 1) } + one(nil, "", 1.5))
        rows.append(row("`1234567890-=") + one(.delete, "delete", 2))
        rows.append(one(.tab, "tab", 1.5) + row("qwertyuiop[]") + one(Key(0x31), "\\", 1.5))
        rows.append(one(.capsLock, "caps", 1.75) + row("asdfghjkl;'") + one(.returnKey, "return", 2.25))
        rows.append(one(.shift, "⇧", 2.25) + row("zxcvbnm,./") + one(.rightShift, "⇧", 2.75))
        rows.append(one(.control, "⌃", 1.5) + one(.command, "⌘", 1.25) + one(.option, "⌥", 1.25) + one(.space, "", 6.25) + one(.rightOption, "⌥", 1.25) + one(.rightCommand, "⌘", 1.25) + one(.rightControl, "⌃", 2.25))
        let u = 2.9, gap = 0.38, deep = Double(rows.count) * u
        let base = slab(15 * u + 1.8, deep + 1.8, 1, radius: 1.7, edge: 0.3, shell); base.eulerAngles.x = -.pi / 2; base.position.y = 0.9; keyboard.addChildNode(base)
        for (r, line) in rows.enumerated() {
            var x = -15 * u / 2
            for (key, text, w) in line {
                let wide = w * u - gap, body = SCNNode(geometry: SCNBox(width: wide, height: 0.9, length: u - gap, chamferRadius: 0.28))
                body.categoryBitMask = Self.solid | 1; body.geometry?.materials = [cap]
                body.position = SCNVector3(x + w * u / 2, 1.75, -deep / 2 + (Double(r) + 0.5) * u)
                let m = SCNMaterial(); m.lightingModel = .constant; m.blendMode = .alpha; m.diffuse.mipFilter = .linear; m.writesToDepthBuffer = false
                let top = SCNNode(geometry: SCNPlane(width: wide, height: u - gap)); top.geometry?.materials = [m]; top.eulerAngles.x = -.pi / 2; top.position.y = 0.46; body.addChildNode(top)
                keyboard.addChildNode(body); keys.append((key ?? .nothing, body, m, text)); x += w * u
            }
        }
        keyboard.position = SCNVector3(0, 0.3, 24); keyboard.eulerAngles.x = 0.07
        scene.rootNode.addChildNode(keyboard); shadow(.keyboard, 62, 31, at: SCNVector3(0, 0.38, 25))
    }

    private func buildMouse() {
        metal(mouseSkin, rough: 0.28); metal(wheelSkin, rough: 0.4)
        let body = SCNNode(geometry: Self.mouseBody()); body.geometry?.materials = [mouseSkin]; body.categoryBitMask = Self.solid | 1; mouse.addChildNode(body)
        wheelSkin.diffuse.contents = Self.ridges; wheelSkin.diffuse.wrapS = .repeat; wheelSkin.emission.contents = NSColor(srgbRed: 0.3, green: 0, blue: 0.27, alpha: 1)
        let tyre = SCNCylinder(radius: 1.35, height: 1.05); tyre.radialSegmentCount = 48; tyre.materials = [wheelSkin]
        let t = SCNNode(geometry: tyre); t.eulerAngles.z = .pi / 2; wheel.addChildNode(t); wheel.position = SCNVector3(0, 2.75, -2.9); mouse.addChildNode(wheel)
        for z in [-2.3, 0.9] {
            let n = slab(2.9, 0.95, 0.5, radius: 0.46, edge: 0.16, hot); n.eulerAngles = SCNVector3(-0.5, -Double.pi / 2, 0); n.position = SCNVector3(-3.72, 2.35, z); sides.addChildNode(n)
        }
        mouse.addChildNode(sides)
        mouse.position = SCNVector3(31, 0.3, 24); mouse.eulerAngles.y = -0.14
        scene.rootNode.addChildNode(mouse); shadow(.mouse, 16, 23, at: SCNVector3(31, 0.42, 25))
    }
    /// A smooth shell: rounded from above, highest under the palm, with its picture laid on from the top.
    private static func mouseBody() -> SCNGeometry {
        let around = 120, up = 40, a = 4.3, b = 7.6, height = 3.7
        func signed(_ v: Double, _ p: Double) -> Double { (v < 0 ? -1 : 1) * pow(abs(v), p) }
        func point(_ i: Int, _ j: Int) -> SIMD3<Double> {
            let t = Double(i) / Double(around) * 2 * .pi, f = Double(j) / Double(up) * .pi / 2
            let out = pow(cos(f), 0.5), long = signed(sin(t), 0.8), waist = 1 - 0.07 * exp(-pow((long + 0.1) * 2.6, 2))
            let x = a * waist * signed(cos(t), 0.8) * out, z = b * long * out
            return SIMD3(x, 0.15 + height * (0.72 + 0.28 * cos((z / b - 0.05) * 1.5)) * pow(sin(f), 0.8), z)
        }
        var at: [SCNVector3] = [], normal: [SCNVector3] = [], uv: [CGPoint] = [], index: [Int32] = []
        for j in 0...up { for i in 0...around {
            let p = point(i, j), side = point(i + 1, j) - point(i - 1, j), rise = point(i, min(j + 1, up)) - point(i, max(j - 1, 0))
            var n = j >= up - 1 ? SIMD3(0, 1, 0) : SIMD3(rise.y * side.z - rise.z * side.y, rise.z * side.x - rise.x * side.z, rise.x * side.y - rise.y * side.x)
            let size = (n * n).sum().squareRoot(); n = size > 0 ? n / size : SIMD3(0, 1, 0)
            if n.x * p.x + n.z * p.z + n.y * 0.5 < 0 { n = -n }
            at.append(SCNVector3(p.x, p.y, p.z)); normal.append(SCNVector3(n.x, n.y, n.z)); uv.append(CGPoint(x: p.x / a / 2 + 0.5, y: p.z / b / 2 + 0.5))
            if j < up, i < around {
                let q = Int32(j * (around + 1) + i), w = Int32(around + 1)
                index += [q, q + w, q + 1, q + 1, q + w, q + w + 1]
            }
        } }
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: at), SCNGeometrySource(normals: normal), SCNGeometrySource(textureCoordinates: uv)], elements: [SCNGeometryElement(indices: index, primitiveType: .triangles)])
        return g
    }

    private func buildLights() {
        scene.lightingEnvironment.contents = Self.studio
        sun.type = .directional; sun.castsShadow = true; sun.shadowMode = .forward; sun.shadowRadius = 4; sun.shadowSampleCount = 16; sun.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.orthographicScale = 90; sun.automaticallyAdjustsShadowProjection = true
        let s = SCNNode(); s.light = sun; s.position = SCNVector3(-60, 95, 80); s.look(at: SCNVector3(0, 0, 0)); scene.rootNode.addChildNode(s)
        bulb.type = .spot; bulb.color = NSColor(srgbRed: 1, green: 0.86, blue: 0.97, alpha: 1); bulb.spotInnerAngle = 20; bulb.spotOuterAngle = 110; bulb.attenuationStartDistance = 10; bulb.attenuationEndDistance = 95
        let b = SCNNode(); b.light = bulb; b.position = SCNVector3(48, 25, -3); b.look(at: SCNVector3(45, 0, 3)); scene.rootNode.addChildNode(b)
    }

    // MARK: The room

    private func add(_ n: SCNNode, _ x: Double, _ y: Double, _ z: Double) { n.position = SCNVector3(x, y, z); scene.rootNode.addChildNode(n) }
    private func round(_ g: SCNGeometry, _ m: SCNMaterial) -> SCNNode { g.materials = [m]; return SCNNode(geometry: g) }

    private func buildRoom() {
        metal(wall, rough: 0.95); metal(slat, rough: 0.8); metal(top, rough: 0.72); metal(mat, rough: 0.9); metal(leaf, rough: 0.55); metal(shade, rough: 0.4); metal(cable, rough: 0.4); leaf.isDoubleSided = true
        for m in books { metal(m, rough: 0.7) }
        add(round(SCNPlane(width: 700, height: 400), wall), 0, 60, -34)
        // Wooden slats behind the monitor.
        let slats = SCNNode()
        for i in -11...11 { let n = round(SCNBox(width: 3.9, height: 130, length: 1.0, chamferRadius: 0.3), slat); n.position = SCNVector3(Double(i) * 4.8, 0, 0); slats.addChildNode(n) }
        let panel = slats.flattenedClone(); panel.castsShadow = false; add(panel, 0, 40, -33.3)
        // Light on the wall, from a strip behind the monitor.
        glow.lightingModel = .constant; glow.diffuse.contents = NSColor.black; glow.emission.contents = Self.halo; glow.blendMode = .add; glow.writesToDepthBuffer = false
        let g = round(SCNPlane(width: 150, height: 96), glow); g.renderingOrder = 5; add(g, 0, 25, -32)
        // The desk, and a mat with the keyboard in the middle.
        let d = slab(420, 172, 2.6, radius: 1, edge: 0.5, top); d.eulerAngles.x = -.pi / 2; add(d, 0, -1.3, 53)
        let m = slab(84, 26, 0.3, radius: 2, edge: 0.1, mat); m.eulerAngles.x = -.pi / 2; add(m, 0, 0.15, 24)
        buildLamp(); buildPlant(); buildShelf(); buildWord()
    }
    /// Scurry's name on the wall, one solid letter at a time, centred by the letters' own outlines.
    private func buildWord() {
        metal(word, rough: 0.35); metal(wordSide, rough: 0.4)
        let font = NSFont.systemFont(ofSize: 100, weight: .black, width: .compressed), line = CTLineCreateWithAttributedString(NSAttributedString(string: "SCURRY", attributes: [.font: font]))
        let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds), size = 18.5 / box.height
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let n = CTRunGetGlyphCount(run); var glyphs = [CGGlyph](repeating: 0, count: n), at = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(run, CFRange(), &glyphs); CTRunGetPositions(run, CFRange(), &at)
            let face = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            for i in 0..<n {
                guard let outline = CTFontCreatePathForGlyph(face, glyphs[i], nil) else { continue }
                let b = outline.boundingBoxOfPath
                var place = CGAffineTransform(scaleX: size, y: size).translatedBy(x: -b.midX, y: -box.minY)
                guard let p = outline.copy(using: &place) else { continue }
                let path = NSBezierPath(cgPath: p); path.flatness = 0.02
                let g = SCNShape(path: path, extrusionDepth: 2.6); g.chamferRadius = 0.22; g.materials = [word, word, wordSide, wordSide, wordSide]
                let l = SCNNode(geometry: g); add(l, (at[i].x + b.midX - box.midX) * size, 35.4, -30.4); letters.append(l)
            }
        }
    }
    private func buildLamp() {
        add(round(SCNCylinder(radius: 5, height: 1), shell), 60, 0.5, -10)
        add(round(SCNCapsule(capRadius: 0.5, height: 31), shell), 60, 15.5, -10)
        let arm = round(SCNCapsule(capRadius: 0.5, height: 15.5), shell); arm.eulerAngles.z = .pi / 2; arm.eulerAngles.y = -0.5; add(arm, 54, 30.5, -6.6)
        let head = round(SCNCone(topRadius: 1.6, bottomRadius: 6, height: 5.5), shade); add(head, 48, 28, -3)
        let light = SCNMaterial(); light.lightingModel = .constant; light.diffuse.contents = NSColor(srgbRed: 1, green: 0.95, blue: 0.99, alpha: 1)
        add(round(SCNSphere(radius: 2.5), light), 48, 25.6, -3)
    }
    private func buildPlant() {
        let pot = round(SCNCone(topRadius: 4.6, bottomRadius: 3.4, height: 8), shell); add(pot, -66, 4, -25)
        for i in 0..<15 {
            let turn = Double(i) * 2.4, up = 0.25 + Double(i % 5) * 0.2, n = round(Self.leaf(length: 15 + Double(i * 7 % 6), width: 4.2), leaf)
            n.eulerAngles = SCNVector3(up, turn, 0); add(n, -66, 7.5, -25)
        }
    }
    private func buildShelf() {
        add(slab(29, 1.2, 9, radius: 0.3, edge: 0.15, shell), 62, 45, -28)
        var x = 49.5
        for (i, b) in [(2.4, 11.0), (1.8, 9.4), (3.0, 12.2), (2.0, 10.2), (2.6, 11.4)].enumerated() {
            add(round(SCNBox(width: b.0, height: b.1, length: 7, chamferRadius: 0.2), books[i % 3]), x + b.0 / 2, 45.6 + b.1 / 2, -28); x += b.0 + 0.15
        }
        add(round(SCNCylinder(radius: 2.6, height: 4.6), shade), 70, 47.9, -28)
        for i in 0..<9 { let n = round(Self.leaf(length: 7 + Double(i % 3) * 2, width: 2.2), leaf); n.eulerAngles = SCNVector3(0.3 + Double(i % 4) * 0.28, Double(i) * 2.4, 0); add(n, 70, 50, -28) }
    }
    /// A leaf that grows up from the origin and bends over.
    private static func leaf(length: Double, width: Double) -> SCNGeometry {
        let steps = 14; var at: [SCNVector3] = [], index: [Int32] = [], y = 0.0, z = 0.0
        for i in 0...steps {
            let t = Double(i) / Double(steps), w = width / 2 * pow(sin(.pi * min(1, t * 0.94 + 0.06)), 0.8) , bend = t * 1.15
            at += [SCNVector3(-w, y, z), SCNVector3(0, y - 0.25 * w * 0.5, z + 0.22 * w), SCNVector3(w, y, z)]
            y += cos(bend) * length / Double(steps); z += sin(bend) * length / Double(steps)
            if i < steps { let a = Int32(i * 3); index += [a, a + 1, a + 3, a + 1, a + 4, a + 3, a + 1, a + 2, a + 4, a + 2, a + 5, a + 4] }
        }
        return smooth(at, index)
    }
    /// Works out the normals, so a shape is shaded smoothly.
    private static func smooth(_ at: [SCNVector3], _ index: [Int32]) -> SCNGeometry {
        var n = [SIMD3<Double>](repeating: .zero, count: at.count)
        func v(_ i: Int32) -> SIMD3<Double> { let p = at[Int(i)]; return SIMD3(p.x, p.y, p.z) }
        for t in stride(from: 0, to: index.count, by: 3) {
            let a = v(index[t]), b = v(index[t + 1]) - a, c = v(index[t + 2]) - a, f = SIMD3(b.y * c.z - b.z * c.y, b.z * c.x - b.x * c.z, b.x * c.y - b.y * c.x)
            for k in 0..<3 { n[Int(index[t + k])] += f }
        }
        let normals = n.map { f -> SCNVector3 in let l = max((f * f).sum().squareRoot(), 1e-9); return SCNVector3(f.x / l, f.y / l, f.z / l) }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: at), SCNGeometrySource(normals: normals)], elements: [SCNGeometryElement(indices: index, primitiveType: .triangles)])
    }

    private func buildLaptop() {
        metal(laptopKeys, rough: 0.6); metal(pad, rough: 0.5); metal(laptopScreen, rough: 0.22)
        laptop.position = SCNVector3(-53, 0, 3); laptop.eulerAngles.y = 0.42; scene.rootNode.addChildNode(laptop)
        func flat(_ n: SCNNode, _ x: Double, _ y: Double, _ z: Double) { n.eulerAngles.x = -.pi / 2; n.position = SCNVector3(x, y, z); laptop.addChildNode(n) }
        flat(slab(32, 22, 0.9, radius: 1.5, edge: 0.2, shell), 0, 0.55, 0)
        laptopKeys.diffuse.contents = Self.laptopKeyboard; flat(slab(27.6, 11, 0.06, radius: 0.6, edge: 0, laptopKeys), 0, 1.0, -3.4)
        flat(slab(12, 7, 0.05, radius: 0.6, edge: 0, pad), 0, 1.0, 6.2)
        // A fingertip of light, for showing a slide along the trackpad's edge.
        fingertip.lightingModel = .constant; fingertip.diffuse.contents = Self.magenta
        finger.geometry = SCNCylinder(radius: 0.9, height: 0.12); finger.geometry?.materials = [fingertip]; finger.opacity = 0; finger.position = SCNVector3(-5, 1.1, 8.6); laptop.addChildNode(finger)
        shadow(.trackpad, 46, 34, at: SCNVector3(-53, 0.03, 3))
        lid.position = SCNVector3(0, 1.0, -10.6); lid.eulerAngles.x = -0.36; laptop.addChildNode(lid)
        let back = slab(32, 21, 0.5, radius: 1.5, edge: 0.15, shell); back.position = SCNVector3(0, 10.6, -0.1); lid.addChildNode(back)
        let black = slab(31.4, 20.4, 0.04, radius: 1.2, edge: 0, frame); black.position = SCNVector3(0, 10.6, 0.17); lid.addChildNode(black)
        laptopScreen.diffuse.contents = NSColor.black; laptopScreen.emission.contents = Self.laptopPicture
        let glass = slab(30.4, 19.2, 0.02, radius: 0.8, edge: 0, laptopScreen); glass.position = SCNVector3(0, 10.7, 0.21); lid.addChildNode(glass)
        // From the Mac's port, along the desk and up to the back of the monitor.
        let port = laptop.convertPosition(SCNVector3(16, 0.6, -6.5), to: nil), plug = slab(1.5, 0.8, 0.7, radius: 0.25, edge: 0.1, shell); plug.position = SCNVector3(16.6, 0.6, -6.5); laptop.addChildNode(plug)
        let out = laptop.convertVector(SCNVector3(1, 0, 0), to: nil)
        let way = [port, SCNVector3(port.x + out.x * 4, 0.5, port.z + out.z * 4), SCNVector3(-28, 0.35, 1), SCNVector3(-18, 0.35, -2), SCNVector3(-9, 0.35, -9), SCNVector3(-5, 0.6, -17), SCNVector3(-2, 7, -17), SCNVector3(-1, 15, -15)]
        scene.rootNode.addChildNode(round(Self.tube(way, radius: 0.34), cable))
    }
    /// A round cable through these points.
    private static func tube(_ p: [SCNVector3], radius: Double) -> SCNGeometry {
        let q = p.map { SIMD3<Double>($0.x, $0.y, $0.z) }, sides = 12, steps = 16; var line: [SIMD3<Double>] = []
        for i in 0..<q.count - 1 {
            let a = q[max(i - 1, 0)], b = q[i], c = q[i + 1], d = q[min(i + 2, q.count - 1)]
            for s in 0..<steps {
                // In small steps with their types written out, because older compilers give up on the whole formula.
                let t = Double(s) / Double(steps), t2: Double = t * t, t3: Double = t2 * t
                let wa: Double = 2 * t2 - t - t3, wb: Double = 2 - 5 * t2 + 3 * t3
                let wc: Double = t + 4 * t2 - 3 * t3, wd: Double = t3 - t2
                var point: SIMD3<Double> = a * wa
                point += b * wb
                point += c * wc
                point += d * wd
                line.append(point * 0.5)
            }
        }
        line.append(q[q.count - 1])
        func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> { SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
        func unit(_ a: SIMD3<Double>) -> SIMD3<Double> { let long: Double = (a * a).sum().squareRoot(); return a / max(long, 1e-9) }
        var at: [SCNVector3] = [], index: [Int32] = [], side = SIMD3<Double>(0, 1, 0)
        for (i, c) in line.enumerated() {
            let next: SIMD3<Double> = line[min(i + 1, line.count - 1)], before: SIMD3<Double> = line[max(i - 1, 0)], along = unit(next - before)
            let lean: Double = (side * along).sum(), off: SIMD3<Double> = along * lean
            side = unit(side - off); let other = cross(along, side)
            for k in 0..<sides { let a: Double = Double(k) / Double(sides) * 2 * .pi, x: SIMD3<Double> = side * (cos(a) * radius), y: SIMD3<Double> = other * (sin(a) * radius), v: SIMD3<Double> = c + x + y; at.append(SCNVector3(v.x, v.y, v.z)) }
            if i > 0 { for k in 0..<sides { let a = Int32((i - 1) * sides + k), b = Int32((i - 1) * sides + (k + 1) % sides), w = Int32(sides); index += [a, b, a + w, b, b + w, a + w] } }
        }
        return smooth(at, index)
    }

    // MARK: Colours

    func dress(dark: Bool, changed: Set<Key>, sideButtons: Bool) {
        let now = "\(dark) \(sideButtons) \(changed.map(\.rawValue).sorted())"; guard now != dressed else { return }; dressed = now
        func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
        shell.diffuse.contents = dark ? c(0.56, 0.42, 0.80) : c(0.88, 0.86, 0.92)
        frame.diffuse.contents = c(0.06, 0.01, 0.12)
        cap.diffuse.contents = dark ? c(0.25, 0.08, 0.44) : c(0.98, 0.97, 1)
        mouseSkin.diffuse.contents = Self.mousePicture(dark: dark)
        wall.diffuse.contents = dark ? c(0.25, 0.02, 0.52) : c(0.99, 0.98, 1)
        slat.diffuse.contents = dark ? c(0.21, 0.01, 0.46) : c(0.97, 0.95, 1)
        pad.diffuse.contents = dark ? c(0.30, 0.10, 0.52) : c(0.96, 0.95, 0.98)
        top.diffuse.contents = dark ? c(0.30, 0.10, 0.52) : c(0.96, 0.95, 0.98)
        mat.diffuse.contents = dark ? c(0.11, 0.01, 0.25) : c(0.80, 0.75, 0.90)
        leaf.diffuse.contents = dark ? c(0.50, 0.30, 0.82) : c(0.52, 0.34, 0.80)
        shade.diffuse.contents = c(0.86, 0, 0.76); cable.diffuse.contents = c(0.94, 0, 0.85)
        books[0].diffuse.contents = c(0.86, 0, 0.76); books[1].diffuse.contents = dark ? c(0.90, 0.87, 0.97) : c(0.45, 0.25, 0.75); books[2].diffuse.contents = c(0.42, 0.14, 0.75)
        word.diffuse.contents = dark ? c(1, 1, 1) : c(0.24, 0.02, 0.48); wordSide.diffuse.contents = c(0.90, 0, 0.80); wordSide.emission.contents = c(0.3, 0, 0.27)
        word.emission.contents = dark ? c(0.80, 0.77, 0.84) : c(0, 0, 0)
        glow.transparency = dark ? 1 : 0.12
        scene.background.contents = dark ? c(0.16, 0, 0.35) : c(0.94, 0.92, 0.98)
        scene.lightingEnvironment.intensity = dark ? 0.8 : 1.1
        sun.intensity = dark ? 520 : 660; sun.color = dark ? c(0.86, 0.80, 1) : NSColor.white; sun.shadowColor = NSColor(srgbRed: 0.08, green: 0, blue: 0.2, alpha: dark ? 0.55 : 0.28)
        bulb.intensity = dark ? 2600 : 300
        for m in shadows.values { m.transparency = dark ? 0.5 : 0.22 }
        sides.isHidden = !sideButtons
        for k in keys {
            let on = changed.contains(k.key); k.body.geometry?.materials = [on ? hot : cap]
            k.legend.diffuse.contents = Self.legend(k.text, wide: (k.body.geometry as! SCNBox).width, ink: on || dark ? .white : c(0.21, 0, 0.44))
        }
    }

    // MARK: Movement

    private func move(_ seconds: Double, _ curve: CAMediaTimingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1), _ change: () -> Void, then: (@MainActor () -> Void)? = nil) {
        SCNTransaction.begin(); SCNTransaction.animationDuration = seconds; SCNTransaction.animationTimingFunction = curve
        if let then { SCNTransaction.completionBlock = { DispatchQueue.main.async { MainActor.assumeIsolated { then() } } } }
        change(); SCNTransaction.commit()
    }
    private func after(_ s: Double, _ f: @escaping @MainActor () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s) { MainActor.assumeIsolated { f() } } }

    /// Looks around the desk a little as the pointer moves.
    func look(x: Double, y: Double, duration: Double = 0.6) {
        move(duration) { eye.eulerAngles = SCNVector3(-0.44 + y * 0.06, x * 0.18, 0) }
    }
    /// Puts the desk between the words at the top and the bottom, as large as it can be.
    func fit(_ size: CGSize, top: CGFloat, bottom: CGFloat) {
        let free = max(size.height - top - bottom, 60), unit = min(free / 77, size.width / 112), half = tan(8 * Double.pi / 180)
        move(0) { camera.position.z = size.height / unit / 2 / half; camera.position.y = (top - bottom) / 2 / unit }
    }
    func lift(_ area: Page.Area?, moves: Bool) {
        move(moves ? 0.35 : 0) {
            for (a, m) in shadows {
                let on = a == area
                node(a)?.position.y = (a == .displays ? 0 : 0.3) + (on ? 1.4 : 0)
                m.diffuse.contents = on ? Self.magenta : NSColor.black
            }
            // The Mac stays where it is, because its cable does.
            pad.emission.contents = area == .trackpad ? NSColor(srgbRed: 0.55, green: 0, blue: 0.5, alpha: 1) : NSColor.black
        }
    }
    /// What Scurry does for each thing.
    func show(_ area: Page.Area) {
        switch area {
        case .mouse:
            scrolled += 0.36
            move(1.5, CAMediaTimingFunction(controlPoints: 0.1, 0.8, 0.2, 1)) {
                wheel.eulerAngles.x -= 2.4
                pageSkin.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(1, 0.5, 1), SCNMatrix4MakeTranslation(0, scrolled, 0))
            }
        case .keyboard:
            ripple()
            after(0.3) { [self] in
                swapped.toggle(); let side = swapped ? 1.0 : -1.0
                move(0.32, CAMediaTimingFunction(name: .easeIn), { page.position = SCNVector3(0, -0.2, 9.5); photo.position = SCNVector3(0, -0.2, 2) }) { [self] in
                    move(0.5) { page.position = SCNVector3(14.4 * side, -0.2, 3.4); photo.position = SCNVector3(-14.4 * side, -0.2, 3.4) }
                }
            }
        case .trackpad:
            // A finger slides up the edge, and the screen follows it.
            move(0) { finger.position = SCNVector3(-5, 1.1, 8.6) }
            move(0.25) { finger.opacity = 1; laptopScreen.emission.intensity = 0.3 }
            after(0.25) { [self] in move(0.9, CAMediaTimingFunction(name: .easeInEaseOut), { finger.position.z = 3.8; laptopScreen.emission.intensity = 1 }) { [self] in move(0.3) { finger.opacity = 0 } } }
        case .displays:
            move(0.55, CAMediaTimingFunction(name: .easeInEaseOut), { light(0.3) }) { [self] in move(0.9, CAMediaTimingFunction(name: .easeInEaseOut)) { light(1) } }
        default: break
        }
    }
    /// A wave through the keys.
    private func ripple() {
        for k in keys {
            let p = k.body.position, d = hypot(p.x + 14, p.z - 7) * 0.014
            k.body.removeAllActions()
            let down = SCNAction.move(to: SCNVector3(p.x, 1.38, p.z), duration: 0.09), up = SCNAction.move(to: SCNVector3(p.x, 1.75, p.z), duration: 0.28)
            down.timingMode = .easeOut; up.timingMode = .easeInEaseOut
            k.body.runAction(.sequence([.wait(duration: d), down, up]))
        }
    }
    private func light(_ v: CGFloat) { screen.emission.intensity = v; laptopScreen.emission.intensity = v; glow.emission.intensity = v; for m in [pageSkin, photoSkin] { m.multiply.contents = NSColor(white: 0.25 + 0.75 * v, alpha: 1) } }

    /// The room wakes up once, when the page first opens: the Mac opens, the monitor lights up, the windows come out.
    func enter() {
        let lidOpen = lid.eulerAngles.x, wall = letters.map(\.position), place = [page.position, photo.position], seat = mouse.position, turned = mouse.eulerAngles.y
        move(0) {
            eye.eulerAngles = SCNVector3(-0.62, 0.55, 0); lid.eulerAngles.x = 1.5; light(0)
            for w in [page, photo] { w.opacity = 0; w.position.z = 0.5; w.scale = SCNVector3(0.7, 0.7, 1) }
            for l in letters { l.opacity = 0; l.eulerAngles.x = 1.4; l.position.z += 10 }
            mouse.position = SCNVector3(seat.x + 16, 13, seat.z + 8); mouse.eulerAngles.y = turned - 2 * .pi; mouse.opacity = 0
        }
        let out = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
        after(0.02) { [self] in look(x: 0, y: 0, duration: 1.9) }
        after(0.15) { [self] in move(1.1, out) { lid.eulerAngles.x = lidOpen } }
        after(0.4) { [self] in move(1.1, out) { mouse.position = seat; mouse.eulerAngles.y = turned; mouse.opacity = 1 } }
        after(0.7) { [self] in move(0.7, CAMediaTimingFunction(name: .easeInEaseOut)) { light(1) } }
        after(0.9) { [self] in ripple() }
        for (i, l) in letters.enumerated() { after(0.35 + Double(i) * 0.08) { [self] in move(0.75, CAMediaTimingFunction(controlPoints: 0.2, 1.25, 0.35, 1)) { l.opacity = 1; l.eulerAngles.x = 0; l.position = wall[i] } } }
        for (i, w) in [page, photo].enumerated() {
            after(1.0 + Double(i) * 0.14) { [self] in move(0.7, CAMediaTimingFunction(controlPoints: 0.2, 1.3, 0.4, 1)) { w.opacity = 1; w.scale = SCNVector3(1, 1, 1); w.position = place[i] } }
        }
    }

    // MARK: Pictures

    /// Pictures are drawn once and shared, then let go with the window.
    private static var shelf: [String: NSImage] = [:]
    static func once(_ name: String, _ make: () -> NSImage) -> NSImage {
        if let i = shelf[name] { return i }
        let i = make(); shelf[name] = i; return i
    }
    static func forgetPictures() { shelf = [:] }

    static func draw(_ w: CGFloat, _ h: CGFloat, _ f: @escaping (CGContext) -> Void) -> NSImage {
        let c = CGContext(data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false); f(c); NSGraphicsContext.restoreGraphicsState()
        return NSImage(cgImage: c.makeImage()!, size: NSSize(width: w, height: h))
    }
    nonisolated static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    static func fade(_ c: CGContext, _ from: CGColor, _ to: CGColor, _ a: CGPoint, _ b: CGPoint) {
        c.drawLinearGradient(CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [from, to] as CFArray, locations: nil)!, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    /// Folds of silk, in the two colours of Scurry. SCNShape lays pictures on in its own units, so this one is set to fill.
    private static var wallpaper: NSImage { once("wallpaper") { silk(1600, 900) } }
    static func silk(_ w: CGFloat, _ h: CGFloat) -> NSImage {
        draw(w, h) { c in
            fade(c, rgb(0.13, 0, 0.32), rgb(0.42, 0, 0.58), .zero, CGPoint(x: w, y: h))
            for i in 0..<9 {
                let t = CGFloat(i) / 8, y = h * (1.02 - t * 1.0), p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: y - h * 0.18))
                p.addCurve(to: CGPoint(x: w, y: y + h * 0.16), control1: CGPoint(x: w * 0.35, y: y + h * 0.42 - t * h * 0.2), control2: CGPoint(x: w * 0.6, y: y - h * 0.5))
                p.addLine(to: CGPoint(x: w, y: 0)); p.addLine(to: .zero); p.closeSubpath()
                c.saveGState(); c.addPath(p); c.clip()
                fade(c, rgb(0.25 + 0.66 * (1 - t), 0, 0.5 + 0.33 * (1 - t), 0.5), rgb(0.16, 0, 0.42, 0.75), CGPoint(x: w * 0.75, y: y + h * 0.2), CGPoint(x: w * 0.45, y: y - h * 0.42))
                c.restoreGState()
            }
        }
    }
    private static var photoPicture: NSImage { once("photoPicture") { draw(620, 590) { c in
        fade(c, rgb(0.98, 0.45, 0.86), rgb(0.33, 0, 0.62), CGPoint(x: 0, y: 130), CGPoint(x: 0, y: 590))
        c.setFillColor(rgb(1, 0.93, 0.99)); c.fillEllipse(in: CGRect(x: 345, y: 290, width: 130, height: 130))
        for (i, hill) in [(250, 90, 0.72, 0.5), (170, 70, 0.46, 0.34), (80, 60, 0.2, 0.18)].enumerated() {
            let y = CGFloat(hill.0), rise = CGFloat(hill.1) * (i == 1 ? -1 : 1), p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: y)); p.addCurve(to: CGPoint(x: 620, y: y + rise * 0.5), control1: CGPoint(x: 190, y: y + rise * 2), control2: CGPoint(x: 380, y: y - rise * 1.4))
            p.addLine(to: CGPoint(x: 620, y: 0)); p.addLine(to: .zero); p.closeSubpath()
            c.saveGState(); c.addPath(p); c.clip(); fade(c, rgb(hill.2 * 0.5, 0, hill.3), rgb(hill.2, 0, hill.3 + 0.2), .zero, CGPoint(x: 300, y: y + 90)); c.restoreGState()
        }
    } } }
    /// A page to scroll. Top and bottom meet, so it can go on for ever.
    private static var pagePicture: NSImage { once("pagePicture") { draw(620, 1180) { c in
        c.setFillColor(rgb(1, 1, 1)); c.fill(CGRect(x: 0, y: 0, width: 620, height: 1180))
        func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: CGColor) { c.setFillColor(color); c.addPath(CGPath(roundedRect: CGRect(x: x, y: 1180 - y - h, width: w, height: h), cornerWidth: min(h / 2, 22), cornerHeight: min(h / 2, 22), transform: nil)); c.fillPath() }
        for i in 0..<2 {
            let y = CGFloat(i) * 590
            bar(44, y + 40, 330, 34, rgb(0.21, 0, 0.44))
            for (n, w) in [532, 500, 420].enumerated() { bar(44, y + 104 + CGFloat(n) * 34, CGFloat(w), 14, rgb(0.21, 0, 0.44, 0.2)) }
            bar(44, y + 222, 532, 200, i == 0 ? rgb(0.94, 0, 0.85) : rgb(0.38, 0.1, 0.7))
            for (n, w) in [532, 470, 510].enumerated() { bar(44, y + 456 + CGFloat(n) * 34, CGFloat(w), 14, rgb(0.21, 0, 0.44, 0.2)) }
        }
    } } }
    static var halo: NSImage { once("halo") { draw(512, 340) { c in
        let stops: [CGFloat] = [0, 0.3, 0.5, 0.7, 0.85, 1], colors = zip(stops, [1, 0.62, 0.34, 0.13, 0.04, 0]).map { rgb(0.62 * CGFloat($0.1), 0, 0.66 * CGFloat($0.1)) }
        c.setFillColor(rgb(0, 0, 0)); c.fill(CGRect(x: 0, y: 0, width: 512, height: 340)); c.translateBy(x: 256, y: 170); c.scaleBy(x: 1, y: 340 / 512)
        c.drawRadialGradient(CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: stops)!, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 256, options: [])
    } } }
    private static var laptopPicture: NSImage { once("laptopPicture") { draw(1000, 632) { c in
        silk(1000, 632).draw(in: NSRect(x: 0, y: 0, width: 1000, height: 632))
        c.setFillColor(rgb(1, 1, 1, 0.22)); c.addPath(CGPath(roundedRect: CGRect(x: 290, y: 22, width: 420, height: 78), cornerWidth: 24, cornerHeight: 24, transform: nil)); c.fillPath()
        for i in 0..<6 { c.setFillColor([rgb(0.94, 0, 0.85), rgb(1, 1, 1), rgb(0.55, 0.3, 0.95)][i % 3]); c.addPath(CGPath(roundedRect: CGRect(x: 308 + i * 66, y: 34, width: 54, height: 54), cornerWidth: 14, cornerHeight: 14, transform: nil)); c.fillPath() }
    } } }
    private static var laptopKeyboard: NSImage { once("laptopKeyboard") { draw(1000, 400) { c in
        c.setFillColor(rgb(0.07, 0.01, 0.15)); c.fill(CGRect(x: 0, y: 0, width: 1000, height: 400)); c.setFillColor(rgb(0.2, 0.08, 0.34))
        for r in 0..<6 { for k in 0..<14 where !(r == 0 && (5...8).contains(k)) { c.addPath(CGPath(roundedRect: CGRect(x: 14 + k * 70, y: 14 + r * 63, width: 62, height: 54), cornerWidth: 9, cornerHeight: 9, transform: nil)) } }
        c.addPath(CGPath(roundedRect: CGRect(x: 364, y: 14, width: 272, height: 54), cornerWidth: 9, cornerHeight: 9, transform: nil)); c.fillPath()
    } } }
    private static var ridges: NSImage { once("ridges") { draw(512, 32) { c in
        for i in 0..<32 { c.setFillColor(i % 2 == 0 ? rgb(0.94, 0, 0.85) : rgb(0.5, 0, 0.46)); c.fill(CGRect(x: i * 16, y: 0, width: 16, height: 32)) }
    } } }
    private static func mousePicture(dark: Bool) -> NSImage {
        draw(840, 1440) { c in
            c.setFillColor(dark ? rgb(0.80, 0.77, 0.88) : rgb(0.84, 0.82, 0.90)); c.fill(CGRect(x: 0, y: 0, width: 840, height: 1440))
            // The front of the mouse is the top of the picture.
            c.setStrokeColor(rgb(0.21, 0, 0.44, 0.6)); c.setLineWidth(11)
            c.move(to: CGPoint(x: 420, y: 1440)); c.addLine(to: CGPoint(x: 420, y: 560))
            c.move(to: CGPoint(x: 0, y: 640)); c.addQuadCurve(to: CGPoint(x: 840, y: 640), control: CGPoint(x: 420, y: 480)); c.strokePath()
            c.setFillColor(rgb(0.1, 0, 0.22)); c.addPath(CGPath(roundedRect: CGRect(x: 350, y: 820, width: 140, height: 340), cornerWidth: 70, cornerHeight: 70, transform: nil)); c.fillPath()
        }
    }
    private static func legend(_ text: String, wide: CGFloat, ink: NSColor) -> NSImage {
        let h: CGFloat = 96, w = h * wide / 2.52
        return draw(w, h) { _ in
            let s = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: text.count > 2 ? 27 : 40, weight: .medium), .foregroundColor: ink.withAlphaComponent(0.9)]), b = s.size()
            s.draw(at: NSPoint(x: (w - b.width) / 2, y: (h - b.height) / 2))
        }
    }
    /// A photo studio: one wide light above, one at each side.
    static var studio: NSImage { once("studio") { draw(256, 128) { c in
        // Soft light needs few pixels, and macOS makes several larger pictures from this one.
        c.scaleBy(x: 0.25, y: 0.25)
        fade(c, rgb(0.20, 0.16, 0.26), rgb(0.80, 0.77, 0.86), .zero, CGPoint(x: 0, y: 512))
        func lamp(_ r: CGRect, _ v: CGFloat) { c.setShadow(offset: .zero, blur: 40, color: rgb(1, 1, 1, v)); c.setFillColor(rgb(1, 1, 1, v)); c.addPath(CGPath(roundedRect: r, cornerWidth: 20, cornerHeight: 20, transform: nil)); c.fillPath() }
        lamp(CGRect(x: 180, y: 400, width: 660, height: 80), 1); lamp(CGRect(x: 90, y: 230, width: 80, height: 170), 0.9); lamp(CGRect(x: 850, y: 230, width: 70, height: 170), 0.7)
    } } }
}

/// A flat piece with rounded corners and soft edges, standing up and facing you.
@MainActor func slab3D(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, radius: CGFloat, edge: CGFloat, _ m: SCNMaterial...) -> SCNNode {
    let path = NSBezierPath(roundedRect: NSRect(x: -w / 2, y: -h / 2, width: w, height: h), xRadius: radius, yRadius: radius); path.flatness = 0.02
    let g = SCNShape(path: path, extrusionDepth: d); g.chamferRadius = edge; g.materials = m
    return SCNNode(geometry: g)
}
