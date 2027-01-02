import ScurryCore
import SwiftUI

/// How far to drag, how long to hold and how fast to double-click, with somewhere safe to try them.
struct GestureFeel: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.uiScale) private var scale
    var body: some View {
        let feel = Binding(get: { model.config.gestures ?? GestureSettings() }, set: { model.config.gestures = $0 == GestureSettings() ? nil : $0 })
        VStack(alignment: .leading, spacing: 22) {
            Beside(alignment: .center, spacing: 26) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Sensitivity").face(.system(size: 15, weight: .semibold))
                        Spacer()
                        if model.config.gestures != nil { Button("Use the usual feel") { withAnimation(.smooth) { model.config.gestures = nil } }.buttonStyle(.plain).foregroundStyle(Color.secondaryText) }
                    }
                    SliderRow(title: L("Drag distance, \(Int(feel.wrappedValue.dragDistance)) points"), low: L("Small move"), high: L("Big move"),
                              value: Binding(get: { feel.wrappedValue.dragDistance }, set: { feel.wrappedValue.dragDistance = ($0 / 5).rounded() * 5 }), range: GestureSettings.dragRange)
                    SliderRow(title: L("Hold time, \(feel.wrappedValue.holdTime.formatted(.number.precision(.fractionLength(2)))) seconds"), low: L("Quick"), high: L("Slow"),
                              value: Binding(get: { feel.wrappedValue.holdTime }, set: { feel.wrappedValue.holdTime = ($0 * 20).rounded() / 20 }), range: GestureSettings.holdRange)
                    SliderRow(title: L("Double-click time, \(feel.wrappedValue.doubleClickTime.formatted(.number.precision(.fractionLength(2)))) seconds"), low: L("Quick"), high: L("Slow"),
                              value: Binding(get: { feel.wrappedValue.doubleClickTime }, set: { feel.wrappedValue.doubleClickTime = ($0 * 20).rounded() / 20 }), range: GestureSettings.doubleClickRange)
                    Text("These apply to every button. If a button has a double-click action, its click waits this long to see if you click again.").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                PracticePad().sized(width: 270, height: 230).frame(maxWidth: scale.isCompact ? .infinity : nil)
            }
            option(L("Show a guide when you hold a button"), L("Hold still for a moment to see what each direction does, and let go to cancel. A button with its own Hold action does that instead."), $model.config.showsGestures)
            option(L("Spaces follow your hand"), L("Dragging to the next Space moves it with you, as on a trackpad. New in this version, and only for a button whose drag left and right change Space. If your Mac doesn't accept it, Scurry goes back to the usual jump."), $model.config.spacesFollow)
            option(L("Keep the pointer still while dragging"), L("It ends where it started, and moves again when you let go."), $model.config.holdsPointer)
        }.toggleStyle(TrailingSwitchStyle()).card()
    }
}

/// Names each gesture while the pointer is over it, instead of carrying it out.
struct PracticePad: View {
    @EnvironmentObject var model: AppModel
    @Local var last: (button: Int, trigger: Trigger, action: Action)? = nil
    @Local var count = 0
    @Local var inside = false
    @Local var lastReport = Date.distantPast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 10) {
            Image(systemName: last?.action.symbol ?? "hand.draw.fill").face(.system(size: 26, weight: .bold)).contentTransition(.symbolEffect(.replace)).sized(height: 34)
            Text(last.map { $0.trigger.title + (count > 1 ? " × \(count)" : "") } ?? L("Try a gesture here")).face(.headline).contentTransition(.numericText())
            Text(last.map { "\(buttonName($0.button)): \($0.action.title)" } ?? (model.status == .active ? "It's practice, so nothing happens on your Mac." : "Turn Scurry on first."))
                .face(.callout).foregroundStyle(Color.secondaryText)
        }
        .multilineTextAlignment(.center).padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(inside ? AnyShapeStyle(Theme.accent.opacity(0.14)) : AnyShapeStyle(Theme.well), in: shape)
        .overlay(shape.strokeBorder(inside ? Theme.accent : Theme.line))
        .contentShape(shape)
        .onHover { over in withAnimation(.smooth(duration: 0.2)) { inside = over }; if over { start() } else { stopSoon() } }
        .onDisappear { model.practise(nil) }
        .accessibilityElement(children: .combine)
    }

    private func start() {
        model.practise { action, button, trigger in
            lastReport = Date()
            withAnimation(.spring(duration: 0.3, bounce: 0.25)) {
                count = last?.trigger == trigger && last?.button == button ? count + 1 : 1
                last = (button, trigger, action)
            }
        }
    }
    /// A long drag can leave the pad while the button is still down, so wait until it has gone quiet.
    private func stopSoon() {
        Task {
            repeat { try? await Task.sleep(for: .seconds(1)) } while !inside && Date().timeIntervalSince(lastReport) < 1
            if !inside { model.practise(nil) }
        }
    }
}
