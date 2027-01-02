import AppKit
import ScurryCore
import SwiftUI

struct TrackpadPage: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var pad: TrackpadController
    @Environment(\.uiScale) private var scale
    private var t: Binding<TrackpadSettings> { $model.config.trackpad }

    var body: some View {
        let s = model.config.trackpad
        PageStack {
            PageHeader(title: L("Trackpad"), subtitle: L("Slide along an edge, or tap a corner. Everything starts off."))
            if !TrackpadController.isPossible { Notice(symbol: "exclamationmark.triangle", title: L("Not available on this Mac"), detail: L("This version of macOS doesn't let Scurry read the trackpad. Everything else still works.")) }
            else if !pad.hasTrackpad { Notice(symbol: "rectangle.and.hand.point.up.left", title: L("No trackpad is connected"), detail: L("Connect one and your choices here start working.")) }
            Group {
                VStack(alignment: .leading, spacing: 18) {
                    option(L("Slide along the edges"), L("One finger on an edge changes a level, as on a dimmer. Hold ⇧⌥ for 1% steps."), t.slides).toggleStyle(TrailingSwitchStyle())
                    PadPicture(settings: s, sliding: pad.sliding, noticed: pad.noticed).frame(maxWidth: .infinity)
                    if s.slides {
                        VStack(spacing: 12) { ForEach([PadEdge.left, .right, .top, .bottom], id: \.self) { edge($0) } }
                        HStack { Button("Swap left and right", systemImage: "arrow.left.arrow.right") { withAnimation(.smooth) { let l = s.left; model.config.trackpad.left = s.right; model.config.trackpad.right = l } }.buttonStyle(PillButtonStyle()); Spacer() }
                        Beside(spacing: 24) {
                            SliderRow(title: L("Width of an edge"), low: "4 mm", high: "20 mm", value: t.edgeWidth, range: TrackpadSettings.widthRange, spoken: Self.millimetres)
                            SliderRow(title: L("Sensitivity"), low: L("Calm"), high: L("Quick"), value: t.sensitivity, range: TrackpadSettings.sensitivityRange, spoken: timesSpoken)
                        }
                    }
                }.card()
                VStack(alignment: .leading, spacing: 14) {
                    Text("Corners").face(.system(size: 15, weight: .semibold))
                    if TrackpadController.tapsClick { Text("Tap to click is on, and two taps would also click what's under the pointer. So corners only offer a hold.").face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
                    ForEach(PadCorner.allCases, id: \.self) { corner($0) }
                    if s.usesCorners { SliderRow(title: L("Size of a corner"), low: "8 mm", high: "25 mm", value: t.cornerSize, range: TrackpadSettings.cornerRange, spoken: Self.millimetres) }
                }.card()
                VStack(alignment: .leading, spacing: 18) {
                    Text("Taps and swipes").face(.system(size: 15, weight: .semibold))
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Three-finger tap")
                            Text("If Look Up also uses it, change that in System Settings > Trackpad.").face(.callout).foregroundStyle(Color.secondaryText)
                        }
                        Spacer(minLength: 12)
                        if s.threeFingerTap == nil { Button("Use as middle click") { model.config.trackpad.threeFingerTap = .system(.middleClick) }.buttonStyle(PillButtonStyle()) }
                        choice(Binding(get: { s.threeFingerTap }, set: { model.config.trackpad.threeFingerTap = $0 }))
                    }
                    option(L("Swipe a title bar to snap its window"), L("Two fingers left or right for half the screen, up to fill it, and down to put it back."), t.titleSwipes).toggleStyle(TrailingSwitchStyle())
                }.card()
                VStack(alignment: .leading, spacing: 18) {
                    Text("Prevent accidents").face(.system(size: 15, weight: .semibold))
                    option(L("Wait after typing"), L("Edges and corners rest for half a second after any key. Scurry sees only how long ago that was."), t.waitsAfterTyping)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) { Text("Only while holding"); Text("Edges and corners work only with this key held.").face(.callout).foregroundStyle(Color.secondaryText) }.accessibilityHidden(true)
                        Spacer(minLength: 12)
                        Picker("Only while holding", selection: t.requiredKey) {
                            Text("No key").tag(ModifierKey?.none)
                            ForEach(ModifierKey.allCases, id: \.self) { Text("\($0.symbol) \($0.title)").tag(ModifierKey?.some($0)) }
                        }.labelsHidden().fixedSize().quiet()
                    }
                    option(L("Use only the lower part of the sides"), L("The top of the sides, where your hand rests, does nothing."), t.lowerPartOnly)
                    option(L("Hold the pointer still while sliding"), L("So the level bar stays on the right screen."), t.holdsPointer)
                    option(L("Feel each step"), L("A small tick under your finger, where the trackpad can make one."), t.ticks)
                    apps(s)
                }.toggleStyle(TrailingSwitchStyle()).card()
            }.disabled(!TrackpadController.isPossible)
            Text("Scurry reads the trackpad only while something here is on. Nothing it reads is kept. Palms are ignored.").face(.callout).foregroundStyle(Color.secondaryText)
        }.onAppear { pad.look() }.animation(.smooth, value: s.slides)
    }
    private static func millimetres(_ v: Double) -> String { L("\(Int(v.rounded())) millimetres") }

    private func edge(_ e: PadEdge) -> some View {
        HStack {
            Text(e.title)
            Spacer(minLength: 12)
            Picker(e.title, selection: Binding(get: { model.config.trackpad[e] }, set: { model.config.trackpad[e] = $0 })) {
                ForEach(EdgeUse.choices(for: e), id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }.labelsHidden().wide().frame(width: 200).quiet()
        }
    }
    private func corner(_ c: PadCorner) -> some View {
        HStack(spacing: 10) {
            Text(c.title)
            Spacer(minLength: 12)
            if !TrackpadController.tapsClick {
                Text("Two taps").foregroundStyle(Color.secondaryText)
                choice(Binding(get: { model.config.trackpad[c].doubleTap }, set: { model.config.trackpad[c].doubleTap = $0 }))
            }
            Text("Hold").foregroundStyle(Color.secondaryText)
            choice(Binding(get: { model.config.trackpad[c].hold }, set: { model.config.trackpad[c].hold = $0 }))
        }
    }
    private func choice(_ a: Binding<Action?>) -> some View {
        ActionMenu(action: Binding(get: { a.wrappedValue }, set: { a.wrappedValue = $0 == .disabled ? nil : $0 })) {
            Text(a.wrappedValue?.title ?? L("Nothing")).lineLimit(1).frame(maxWidth: 150).fixedSize(horizontal: true, vertical: false).pillLabel().background(Theme.raised, in: Capsule())
        }
    }
    private func apps(_ s: TrackpadSettings) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Off in these apps")
                Text(s.offApps.isEmpty ? L("For games and drawing apps, for example.") : s.offApps.map { appName(Opener.app("", $0)?.path ?? $0) }.formatted(.list(type: .and))).face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Menu {
                Button("Add an app…") { if let url = chooseApp(), let id = Bundle(url: url)?.bundleIdentifier, !s.offApps.contains(id) { model.config.trackpad.offApps.append(id) } }
                if !s.offApps.isEmpty { Divider(); ForEach(s.offApps, id: \.self) { id in Button("Remove \(appName(Opener.app("", id)?.path ?? id))") { model.config.trackpad.offApps.removeAll { $0 == id } } } }
            } label: { Text("Change").pillLabel() }.pillMenu()
        }
    }
}

/// The trackpad from above. Edges and corners that do something are magenta, and light up as you use them.
struct PadPicture: View {
    var settings: TrackpadSettings, sliding: PadEdge?, noticed: String?
    @Environment(\.uiScale) private var scale
    var body: some View {
        let k = scale.layout, w = 360 * k, h = 222 * k, mm = w / 130, edge = settings.edgeWidth * mm, size = settings.cornerSize * mm
        let shape = RoundedRectangle(cornerRadius: 16 * k, style: .continuous)
        ZStack {
            shape.fill(Theme.raised)
            if settings.slides {
                ForEach(PadEdge.allCases, id: \.self) { e in
                    if settings[e] != .off {
                        let tall = e == .left || e == .right
                        ZStack {
                            Rectangle().fill(Theme.fill.opacity(sliding == e ? 1 : 0.55))
                            Image(systemName: settings[e].symbol).face(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        }
                        .frame(width: tall ? edge : w, height: tall ? h : edge)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: e == .left ? .leading : e == .right ? .trailing : e == .top ? .top : .bottom)
                    }
                }
            }
            ForEach(settings.corners.filter { $0.hold != nil || $0.doubleTap != nil }, id: \.corner) { c in
                RoundedRectangle(cornerRadius: 10 * k, style: .continuous).fill(Theme.accent.opacity(noticed == c.corner.title ? 1 : 0.7)).frame(width: size, height: size)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: c.corner == .topLeft ? .topLeading : c.corner == .topRight ? .topTrailing : c.corner == .bottomLeft ? .bottomLeading : .bottomTrailing)
            }
            Text(noticed ?? sliding.map { settings[$0].title } ?? L("Try it")).face(.system(size: 15, weight: .semibold)).foregroundStyle(noticed == nil && sliding == nil ? Color.secondaryText : .ink).contentTransition(.opacity)
        }
        .frame(width: w, height: h).clipShape(shape).overlay(shape.strokeBorder(Theme.line))
        .animation(.smooth(duration: 0.18), value: sliding).animation(.smooth(duration: 0.18), value: noticed).animation(.smooth, value: settings)
        .accessibilityHidden(true)
    }
}
