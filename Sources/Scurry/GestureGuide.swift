import AppKit
import ScurryCore
import SwiftUI

/// What the button being held can do.
struct GestureHint: Equatable, Sendable {
    var button: Int, actions: [Trigger: Action]
    /// The way the mouse is going so far.
    var leaning: Trigger?
}

/// A card that appears by the pointer when a button is held still. It never takes clicks or keys.
@MainActor final class GestureGuide {
    fileprivate final class Current: ObservableObject { @Published var hint: GestureHint; init(_ h: GestureHint) { hint = h } }
    private var panel: NSPanel?
    private var current: Current?

    /// nil puts it away.
    func show(_ hint: GestureHint?, zoom: CGFloat) {
        guard let hint else { hide(); return }
        if let current {
            withAnimation(.spring(duration: 0.25, bounce: 0.3)) { current.hint = hint }
            return
        }
        let current = Current(hint), host = NSHostingView(rootView: GuideCard(current: current).environment(\.uiScale, UIScale(zoom: zoom)))
        let size = host.fittingSize, pointer = NSEvent.mouseLocation
        var origin = CGPoint(x: pointer.x - size.width / 2, y: pointer.y - size.height / 2)
        if let area = (NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main)?.visibleFrame {
            origin.x = max(area.minX, min(origin.x, area.maxX - size.width)); origin.y = max(area.minY, min(origin.y, area.maxY - size.height))
        }
        let p = NSPanel(contentRect: CGRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.appearance = NSAppearance(named: .darkAqua)
        p.ignoresMouseEvents = true; p.level = .statusBar; p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        p.contentView = host
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.14; p.animator().alphaValue = 1 }
        panel = p; self.current = current
        if NSWorkspace.shared.isVoiceOverEnabled {
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: hint.spoken, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        }
    }
    private func hide() {
        guard let p = panel else { return }
        panel = nil; current = nil
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.12; p.animator().alphaValue = 0 }, completionHandler: { MainActor.assumeIsolated { p.orderOut(nil); p.contentView = nil } })
    }
}

extension GestureHint {
    func action(_ t: Trigger) -> Action? { actions[t].flatMap { $0 == .disabled ? nil : $0 } }
    var hasDrags: Bool { Trigger.drags.contains { action($0) != nil } }
    /// The rows under the picture.
    var others: [(trigger: Trigger, words: String, action: Action)] {
        [(.scrollUp, "Turn the wheel up"), (.scrollDown, "Turn the wheel down"), (.withMiddle, "Press the wheel"), (.withButton4, "Press Button 4"), (.withButton5, "Press Button 5")]
            .compactMap { t, words in action(t).map { (t, words, $0) } }
    }
    var spoken: String {
        let drags = [(Trigger.dragLeft, "left"), (.dragRight, "right"), (.dragUp, "up"), (.dragDown, "down")].compactMap { t, way in action(t).map { "Drag \(way): \($0.title)." } }
        return ([buttonName(button) + "."] + drags + others.map { "\($0.words): \($0.action.title)." }).joined(separator: " ")
    }
}

private struct GuideCard: View {
    @ObservedObject var current: GestureGuide.Current
    @Environment(\.uiScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let spots: [(Trigger, CGPoint)] = [(.dragUp, CGPoint(x: 185, y: 44)), (.dragLeft, CGPoint(x: 60, y: 138)), (.dragRight, CGPoint(x: 310, y: 138)), (.dragDown, CGPoint(x: 185, y: 236))]

    var body: some View {
        let hint = current.hint, k = scale.layout, shape = RoundedRectangle(cornerRadius: 30 * k, style: .continuous)
        VStack(spacing: 12 * k) {
            if hint.hasDrags {
                ZStack {
                    ForEach(Self.spots, id: \.0) { t, p in
                        if hint.action(t) != nil {
                            // Towards the circle, not the words beside it.
                            Tendril(end: CGPoint(x: p.x * k, y: (p.y + (t == .dragUp ? 16 : -16)) * k), bend: 16 * k)
                                .stroke(Theme.accent.opacity(hint.leaning == t ? 1 : 0.6), style: StrokeStyle(lineWidth: (hint.leaning == t ? 5 : 2.5) * k, lineCap: .round))
                        }
                    }
                    name(hint)
                    ForEach(Self.spots, id: \.0) { t, p in
                        if let action = hint.action(t) { direction(action, isOn: hint.leaning == t, wordsFirst: t == .dragUp).position(x: p.x * k, y: p.y * k) }
                    }
                }.sized(width: 370, height: 280)
            } else { name(hint) }
            if !hint.others.isEmpty {
                VStack(spacing: 7 * k) {
                    ForEach(hint.others, id: \.trigger) { o in
                        HStack(spacing: 10 * k) {
                            Text(o.words).foregroundStyle(Color.secondaryText)
                            Spacer(minLength: 12)
                            Text(o.action.title).fontWeight(.semibold).lineLimit(1)
                            Image(systemName: o.action.symbol).face(.system(size: 13, weight: .bold)).sized(width: 20)
                        }
                    }
                }.padding(14 * k).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16 * k, style: .continuous))
            }
            Text("Let go to cancel").face(.callout).foregroundStyle(Color.secondaryText)
        }
        .face(.body).foregroundStyle(.white).sized(width: 370).padding(18 * k)
        .background {
            ZStack {
                Theme.base
                RadialGradient(colors: [Theme.accent.opacity(0.35), .clear], center: .topTrailing, startRadius: 0, endRadius: 300 * k)
            }.clipShape(shape).shadow(color: .black.opacity(0.4), radius: 14, y: 6)
        }
        .overlay(shape.strokeBorder(.white.opacity(Theme.strong ? 0.8 : 0.2)))
        .padding(28)
        .fixedSize()
    }

    private func name(_ hint: GestureHint) -> some View {
        Text(buttonName(hint.button)).textCase(.uppercase).face(.poster(22)).fixedSize()
            .padding(.horizontal, 16 * scale.layout).padding(.vertical, 8 * scale.layout).background(.white.opacity(0.16), in: Capsule()).background(Theme.base, in: Capsule())
    }
    private func direction(_ action: Action, isOn: Bool, wordsFirst: Bool) -> some View {
        let words = Text(action.title).face(.system(size: 12, weight: .semibold)).lineLimit(2).multilineTextAlignment(.center)
        return VStack(spacing: 5 * scale.layout) {
            if wordsFirst { words.frame(maxHeight: .infinity, alignment: .bottom) }
            Image(systemName: action.symbol).face(.system(size: 18, weight: .bold)).sized(width: 46, height: 46)
                .background { Circle().fill(Theme.base); Circle().fill(isOn ? Theme.fill : .white.opacity(0.18)) }
                .scaleEffect(isOn && !reduceMotion ? 1.18 : 1)
            if !wordsFirst { words.frame(maxHeight: .infinity, alignment: .top) }
        }.sized(width: 118, height: 84)
    }
}
