import ScurryCore
import SwiftUI

/// Tilts content in 3D towards the pointer. Driven only by pointer movement: there is no
/// running animation, so it costs nothing while the pointer is elsewhere.
struct Tilt<Content: View>: View {
    var degrees = 14.0
    /// Receives the tilt, -1...1 on each axis, for moving inner layers by different amounts.
    @ViewBuilder var content: (CGSize) -> Content
    @Local var tilt = CGSize.zero
    @Local var size = CGSize(width: 1, height: 1)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content(tilt)
            .rotation3DEffect(.degrees(tilt.width * degrees), axis: (0, 1, 0), perspective: 0.6)
            .rotation3DEffect(.degrees(-tilt.height * degrees), axis: (1, 0, 0), perspective: 0.6)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onContinuousHover { phase in
                guard !reduceMotion else { return }
                switch phase {
                case .active(let p):
                    let x = p.x / max(size.width, 1) * 2 - 1, y = p.y / max(size.height, 1) * 2 - 1
                    withAnimation(.interactiveSpring(response: 0.25, dampingFraction: 0.8)) {
                        tilt = CGSize(width: min(max(x, -1), 1), height: min(max(y, -1), 1))
                    }
                case .ended: withAnimation(.spring(duration: 0.7, bounce: 0.45)) { tilt = .zero }
                }
            }
    }
}

/// Spins once like a coin when it appears and again when clicked.
struct CoinSpin<Content: View>: View {
    @ViewBuilder var content: Content
    @Local var turns = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        content.rotation3DEffect(.degrees(turns * 360), axis: (0, 1, 0), perspective: 0.5)
            .onAppear(perform: spin).onTapGesture(perform: spin)
    }
    private func spin() { if !reduceMotion { withAnimation(.spring(duration: 0.7, bounce: 0.2)) { turns += 1 } } }
}

/// A mouse built from stacked layers. Its middle and side buttons can be clicked to select them.
struct MouseArt: View {
    var selected: Int?
    /// The wheel turns each time this changes.
    var spins = 0
    var onSelect: (Int) -> Void
    @Local var hovered: Int? = nil
    @Local var landed = false
    @Local var roll = 0.0
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Tilt(degrees: 22) { t in
            ZStack {
                // A gradient instead of a blur: same glow, no off-screen filter pass.
                RadialGradient(colors: [Theme.accent.opacity(0.65), .clear], center: .center, startRadius: 30, endRadius: 135)
                    .frame(width: 270, height: 270)
                    .offset(x: -t.width * 12, y: -t.height * 12)
                Capsule().fill(Theme.base.opacity(0.55)).frame(width: 128, height: 220).offset(x: -t.width * 9, y: 9 - t.height * 9)
                ZStack {
                    Capsule().fill(LinearGradient(colors: [.white, Color(white: 0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    RadialGradient(colors: [.white.opacity(0.95), .clear], center: .init(x: 0.5 + t.width * 0.45, y: 0.3 + t.height * 0.4),
                                   startRadius: 0, endRadius: 85)
                    Path { p in
                        p.move(to: CGPoint(x: 67, y: 0)); p.addLine(to: CGPoint(x: 67, y: 92))
                        p.move(to: CGPoint(x: 0, y: 92)); p.addQuadCurve(to: CGPoint(x: 134, y: 92), control: CGPoint(x: 67, y: 110))
                    }.stroke(Theme.base.opacity(0.22), lineWidth: 1.5)
                }.frame(width: 134, height: 226).clipShape(Capsule())
                part(2, width: 22, height: 50).offset(x: t.width * 7, y: -62 + t.height * 7)
                if model.config.hasSideButtons {
                part(4, width: 13, height: 36).offset(x: -66 + t.width * 3, y: -14 + t.height * 3)
                part(3, width: 13, height: 36).offset(x: -66 + t.width * 3, y: 28 + t.height * 3)
                }
            }.frame(width: 180, height: 250)
        }
        .rotation3DEffect(.degrees(landed || reduceMotion ? 0 : -65), axis: (0.4, 1, 0), perspective: 0.6)
        .scaleEffect(landed || reduceMotion ? 1 : 0.8)
        .onChange(of: spins) { if !reduceMotion { roll += 3 } }
        .onAppear {
            guard !model.playedEntrance, !reduceMotion else { landed = true; return }
            // Next turn, so everything on this page still sees the first entrance.
            Task { model.playedEntrance = true }
            withAnimation(.spring(duration: 0.7, bounce: 0.3)) { landed = true }
            roll += 4
        }
    }

    private func part(_ n: Int, width: CGFloat, height: CGFloat) -> some View {
        let lit = selected == n || hovered == n
        return Button {
            onSelect(n)
            if n == 2, !reduceMotion { roll += 3 }
        } label: {
            Capsule().fill(lit || selected == nil ? Theme.accent : Theme.base.opacity(0.75))
                .overlay { if n == 2 { RollingWheel(turns: roll).clipShape(Capsule()).allowsHitTesting(false) } }
                .overlay(LinearGradient(colors: [.black.opacity(0.35), .clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom).clipShape(Capsule()))
                .frame(width: width, height: height)
                .background(Capsule().fill(Theme.accent.opacity(lit ? 0.35 : 0)).padding(-5))
                .scaleEffect(lit ? 1.12 : 1)
                .padding(5).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(buttonName(n)).accessibilityLabel(buttonName(n)).accessibilityAddTraits(selected == n ? .isSelected : [])
        .onHover { inside in withAnimation(.spring(duration: 0.3, bounce: 0.4)) { hovered = inside ? n : nil } }
    }
}

/// Ridges on a turning cylinder: they bunch up towards the top and bottom edges.
struct WheelRidges: Shape {
    var phase: Double
    func path(in r: CGRect) -> Path {
        Path { p in
            let fraction = phase - phase.rounded(.down)
            for i in 0..<7 {
                let angle = ((Double(i) + fraction) / 7 - 0.5) * .pi
                let y = r.midY + sin(angle) * r.height / 2
                p.move(to: CGPoint(x: r.minX, y: y)); p.addLine(to: CGPoint(x: r.maxX, y: y))
            }
        }
    }
}

/// The real motion of one wheel notch, computed by the same code that scrolls.
struct MotionCurve: View {
    var settings: ScrollSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) { HStack { heading; Spacer(); numbers }; VStack(alignment: .leading, spacing: 2) { heading; numbers } }
            GeometryReader { g in
                let line = path(in: g.size)
                ZStack {
                    line.fill(LinearGradient(colors: [Theme.accent.opacity(0.40), .clear], startPoint: .top, endPoint: .bottom))
                    line.stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            }.sized(height: 130).accessibilityHidden(true)
            HStack { Text("Wheel turns"); Spacer(); Text("1 second") }.face(.caption).foregroundStyle(Color.secondaryText).accessibilityHidden(true)
        }
    }

    private var heading: some View { Text("How one notch moves").face(.headline).fixedSize() }
    private var numbers: some View {
        Text(settings.smooth ? "\(Int(WheelTuner.pixelsPerLine * settings.speed)) px over \(duration) ms" : "Jumps straight away").fixedSize()
            .foregroundStyle(Color.secondaryText).monospacedDigit().contentTransition(.numericText()).animation(.snappy, value: settings)
    }

    private var duration: Int {
        var s = SmoothScroller(), frames = 0; s.glide = WheelTuner.glide(settings.smoothness)
        s.add(dx: 0, dy: WheelTuner.pixelsPerLine * settings.speed)
        while s.isActive, frames < 480 { _ = s.step(dt: 1.0 / 240); frames += 1 }
        return frames * 1000 / 240
    }

    /// Speed per frame at 240 Hz. A large distance keeps whole-pixel rounding out of the drawing.
    private var samples: [Double] {
        var s = SmoothScroller(); s.glide = WheelTuner.glide(settings.smoothness)
        s.add(dx: 0, dy: 100_000)
        var travelled = 0.0, out: [Double] = []
        while s.isActive, travelled < 99_950, out.count < 480 { let d = Double(s.step(dt: 1.0 / 240).dy); travelled += d; out.append(d) }
        return out
    }

    private func path(in size: CGSize) -> Path {
        let frames = 240.0
        var values = settings.smooth ? samples : [1, 0]
        let peak = values.max() ?? 1
        while Double(values.count) <= frames { values.append(0) }
        // Taller for faster scrolling, on a scale that still fits the top speed.
        let height = size.height * (0.45 + 0.5 * settings.speed / 4)
        return Path { p in
            p.move(to: CGPoint(x: 0, y: size.height))
            for (i, v) in values.enumerated() where Double(i) <= frames {
                p.addLine(to: CGPoint(x: size.width * Double(i + 1) / (frames + 1), y: size.height - height * v / peak))
            }
        }
    }
}

/// One light strand trailing from the mouse. `sway` follows the pointer.
struct Strand: Shape {
    /// Height of the mouse the strands hang from, as a share of the picture.
    static let mouseY = 0.60
    var index: Int
    var sway: Double
    /// Draws the same picture larger, so its curves keep their shape.
    var scale = 1.0
    var animatableData: Double { get { sway } set { sway = newValue } }

    func path(in rect: CGRect) -> Path {
        let r = CGRect(x: 0, y: 0, width: rect.width / scale, height: rect.height / scale)
        let i = Double(index), spread = i / 8
        let start = CGPoint(x: r.width * 0.72 - 44 + i * 3, y: r.height * Self.mouseY + 90 + i)
        let end = CGPoint(x: r.width * (0.01 + 0.40 * spread) + sway * (26 + i * 3), y: r.height * (0.76 + 0.24 * abs(sin(i * 1.9 + 0.6))))
        let wave = sin(i * 2.4) * 46
        return Path { p in
            p.move(to: start)
            p.addCurve(to: end,
                       control1: CGPoint(x: r.width * 0.56 + wave - sway * 34, y: r.height * 1.02 + wave * 0.3),
                       control2: CGPoint(x: r.width * (0.18 + 0.3 * spread) + sway * 44, y: r.height * 0.50 + wave * 1.2))
        }.applying(CGAffineTransform(scaleX: scale, y: scale))
    }
}

/// The signature picture: the name in poster type, with the mouse drifting in front like a deep-sea creature.
/// It moves in short bursts with rest in between, and stops when the window isn't in use.
struct DepthsHero: View {
    var onSelect: (Int) -> Void
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var windowState
    @Local var drawn = 0.0
    @Local var burst = 0
    @Environment(\.uiScale) private var scale

    var body: some View {
        let k = scale.layout
        Tilt(degrees: 4) { t in
            ZStack {
                PosterWord(text: "SCURRY", burst: burst, moves: !reduceMotion).offset(x: -t.width * 6, y: -t.height * 4)
                    .accessibilityElement(children: .ignore).accessibilityLabel("Scurry").accessibilityAddTraits(.isHeader)
                ForEach(0..<9, id: \.self) { i in
                    let strand = Strand(index: i, sway: t.width, scale: k).trim(from: 0, to: drawn)
                    // A wide faint stroke under a thin bright one reads as glow without a blur filter.
                    strand.stroke(Theme.accent.opacity(0.16), style: StrokeStyle(lineWidth: 12 * k, lineCap: .round))
                    strand.stroke(LinearGradient(colors: [Theme.accent.opacity(0.15), Theme.accent, .white], startPoint: .leading, endPoint: .init(x: 0.75, y: 0.4)),
                                  style: StrokeStyle(lineWidth: (i.isMultiple(of: 3) ? 3.5 : 1.6) * k, lineCap: .round))
                }.allowsHitTesting(false).accessibilityHidden(true)
                StrandLights(burst: burst, sway: t.width, scale: k).allowsHitTesting(false).accessibilityHidden(true)
                GeometryReader { g in
                    Darting(burst: burst, scale: k) {
                        MouseArt(selected: nil, spins: burst, onSelect: onSelect).scaleEffect(k).rotationEffect(.degrees(24)).environmentObject(model)
                    }
                    .frame(width: 320 * k, height: 320 * k)
                    .position(x: g.size.width * 0.72 + t.width * 10, y: g.size.height * Strand.mouseY + t.height * 8)
                }
            }
        }
        .frame(height: 400 * k)
        .onAppear {
            // Read before the mouse marks the entrance as played.
            if model.playedEntrance || reduceMotion { drawn = 1 } else { withAnimation(.easeOut(duration: 1.1)) { drawn = 1 } }
        }
        .task(id: windowState == .key && !reduceMotion) {
            guard windowState == .key, !reduceMotion else { return }
            var rest = 2.0
            while (try? await Task.sleep(for: .seconds(rest))) != nil { burst += 1; rest = 6 }
        }
    }
}
