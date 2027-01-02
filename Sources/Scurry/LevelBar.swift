import ScurryCore
import AppKit
import ScurryCore
import SwiftUI

/// A level as one thick capsule that fills with light. Words on top change colour exactly where the light reaches.
struct LevelCapsule<Words: View>: View {
    /// nil means muted.
    var level: Double?
    @ViewBuilder var words: Words
    var body: some View {
        GeometryReader { g in
            let h = g.size.height, l = min(max(level ?? 0, 0), 1), width = l > 0 ? h + (g.size.width - h) * l : 0
            let fill = Capsule().frame(width: width).frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                Capsule().fill(.ink.opacity(0.1))
                words.foregroundStyle(.ink)
                LinearGradient(colors: [Color(red: 0.55, green: 0.02, blue: 0.86), Theme.fill, Color(red: 0.90, green: 0, blue: 0.80)], startPoint: .leading, endPoint: .trailing)
                    .overlay { LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.02), .black.opacity(0.1)], startPoint: .top, endPoint: .bottom) }
                    .overlay { words.foregroundStyle(.white) }
                    .mask { fill }
                // The edge of the light.
                Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1).frame(width: width).frame(maxWidth: .infinity, alignment: .leading).opacity(width > 0 ? 1 : 0)
            }
        }
    }
}

/// A level you can drag, in the menu bar panel.
struct LevelSlider: View {
    var symbol: String, label: String, value: Double, words: String, set: (Double) -> Void
    @Environment(\.uiScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Local var held = false
    var body: some View {
        let k = scale.layout, h = 34 * k
        GeometryReader { g in
            LevelCapsule(level: value) {
                HStack(spacing: 8 * k) {
                    Image(systemName: symbol).face(.system(size: 14, weight: .semibold)).frame(width: 18 * k).contentTransition(.symbolEffect(.replace))
                    Spacer(minLength: 0)
                    Text(words).face(.system(size: 12, weight: .semibold)).monospacedDigit().contentTransition(.numericText(value: value))
                }.padding(.horizontal, 11 * k)
            }
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0).onChanged { d in held = true; set(min(max((d.location.x - h / 2) / max(g.size.width - h, 1), 0), 1)) }.onEnded { _ in held = false })
        }
        .frame(height: h)
        .scaleEffect(held && !reduceMotion ? 1.02 : 1).animation(.smooth(duration: 0.2), value: held).animation(.smooth(duration: 0.12), value: value)
        .accessibilityRepresentation { Slider(value: Binding(get: { value }, set: set), in: 0...1) { Text(label) }.accessibilityValue(words) }
    }
}

/// Shows a level for a moment on the display that's changing.
@MainActor final class LevelBar {
    final class Current: ObservableObject { @Published var symbol = ""; @Published var name = ""; @Published var level: Double? = 0; @Published var isShown = false; /// Pushed past the end: -1 or 1.
        @Published var push = 0.0 }
    private let current = Current()
    private var panel: NSPanel?, shownOn: CGDirectDisplayID?, hiding: Task<Void, Never>?

    static func speaker(_ level: Double, _ isMuted: Bool) -> String {
        isMuted ? "speaker.slash.fill" : level == 0 ? "speaker.fill" : level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }
    /// nil means muted.
    func show(_ symbol: String, _ name: String, _ level: Double?, on d: CGDirectDisplayID) {
        guard let screen = NSScreen.showing(d) else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, again = current.isShown && current.level == level && current.symbol == symbol
        if again, !still, let level, level == 0 || level == 1 {
            withAnimation(.smooth(duration: 0.1)) { current.push = level == 0 ? -1 : 1 }
            withAnimation(.bouncy(duration: 0.45, extraBounce: 0.15).delay(0.1)) { current.push = 0 }
        }
        withAnimation(.smooth(duration: 0.22)) { current.symbol = symbol; current.level = level }
        current.name = name
        let size = LevelBarView.size, frame = CGRect(x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.minY + 44, width: size.width, height: size.height)
        if panel == nil {
            current.isShown = false
            let p = ScreenCovers.make(frame, NSHostingView(rootView: LevelBarView(current: current)))
            p.level = .statusBar; p.orderFrontRegardless(); panel = p
        } else if shownOn != d { panel?.setFrame(frame, display: true) }
        withAnimation(still ? .linear(duration: 0.1) : .bouncy(duration: 0.38, extraBounce: 0.04)) { current.isShown = true }
        shownOn = d
        hiding?.cancel()
        hiding = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(1.3))) != nil, let self, let p = panel else { return }
            withAnimation(.smooth(duration: 0.28)) { self.current.isShown = false }
            guard (try? await Task.sleep(for: .seconds(0.32))) != nil else { return }
            p.orderOut(nil); p.contentView = nil; panel = nil
        }
    }
}

struct LevelBarView: View {
    static let size = CGSize(width: 420, height: 140)
    @ObservedObject var current: LevelBar.Current
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        LevelCapsule(level: current.level) {
            HStack(spacing: 12) {
                Image(systemName: current.symbol).font(.system(size: 21, weight: .semibold)).frame(width: 30).contentTransition(.symbolEffect(.replace))
                Text(current.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 10)
                Text(current.level?.percent ?? L("Muted")).font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText(value: current.level ?? 0)).fixedSize()
            }.padding(.leading, 14).padding(.trailing, 20)
        }
        .frame(width: 312, height: 52).padding(6)
        .glass(Capsule(), tint: Theme.base.opacity(0.5))
        .scaleEffect(x: 1 + abs(current.push) * 0.025, y: 1 - abs(current.push) * 0.05, anchor: current.push < 0 ? .trailing : .leading)
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
        .scaleEffect(current.isShown || reduceMotion ? 1 : 0.86).offset(y: current.isShown || reduceMotion ? 0 : 16).opacity(current.isShown ? 1 : 0)
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityElement(children: .ignore)
    }
}

