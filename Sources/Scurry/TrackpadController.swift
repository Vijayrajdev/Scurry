import AppKit
import ScurryCore
import SwiftUI

/// Turns what the trackpad reader finds into brightness, volume and everything else. Off until someone turns something on.
@MainActor final class TrackpadController: ObservableObject {
    /// What a finger is doing now, for the page's picture.
    @Published private(set) var sliding: PadEdge?
    /// The last corner, tap or swipe, for a moment.
    @Published private(set) var noticed: String?
    @Published private(set) var hasTrackpad = false
    @Published private(set) var canTick = true

    private unowned let model: AppModel
    private let reader = TouchReader(), runner: ActionRunner
    private var steps = SlideSteps(), isHeld = false, watch: Timer?, clearing: Task<Void, Never>?
    private var connected = Set<UInt64>(), front: String?

    init(model: AppModel, runner: ActionRunner) {
        self.model = model; self.runner = runner
        reader.onOutput = { [weak self] o, length in
            // In order, and away from the trackpad's own thread.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.act(o, length) } }
        }
    }

    private var settings: TrackpadSettings { model.config.trackpad }
    static var isPossible: Bool { Multitouch.isHere }
    /// With tap to click on, two taps in a corner would also click whatever is under the pointer.
    static var tapsClick: Bool {
        ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"].contains { (CFPreferencesCopyAppValue("Clicking" as CFString, $0 as CFString) as? NSNumber)?.boolValue == true }
    }

    func settingsChanged() {
        let isOn = !model.isPaused && model.hasPermission && !model.showsGuide
        let off = front.map { id in settings.offApps.contains(id) || model.config.appProfiles.first { $0.bundleID == id }?.isOff == true } ?? false
        var s = settings
        if Self.tapsClick { for i in s.corners.indices { s.corners[i].doubleTap = nil } }
        reader.set(isOn ? s : nil, isBlocked: off)
        if isOn, s.isNeeded { canTick = reader.hasTicks || !s.ticks }
    }
    func appChanged(_ id: String?) { front = id; settingsChanged() }
    /// A trackpad may have come or gone.
    func look() {
        let now = TouchReader.connected()
        hasTrackpad = !now.isEmpty
        if now != connected { connected = now; end(); reader.stop(); settingsChanged() }
    }
    func woke() { end(); reader.stop(); settingsChanged() }
    func shutDown() { reader.stop(); end() }

    private func act(_ o: PadRecognizer.Output, _ length: Double) {
        switch o {
        case .slideBegan(let e):
            sliding = e; steps = SlideSteps()
            hold()
        case .slid(let e, let mm):
            guard sliding == e else { return }
            slide(settings[e], mm, length)
        case .slideEnded: end()
        case .doubleTapped(let c): notice(c.title); run(settings[c].doubleTap)
        case .held(let c): notice(c.title); run(settings[c].hold)
        case .threeFingerTap: notice(L("Three-finger tap")); run(settings.threeFingerTap)
        case .swiped(let way):
            guard settings.titleSwipes, TitleBar.isUnderPointer, let p = Self.snaps[way] else { return }
            notice(p.title); runner.snapPointed(p)
        }
    }
    private static let snaps: [Trigger: SnapPosition] = [.dragLeft: .leftHalf, .dragRight: .rightHalf, .dragUp: .maximize, .dragDown: .restore]
    private func run(_ a: Action?) { if let a { runner.run(a, button: -3, trigger: .click) } }
    private func notice(_ t: String) {
        noticed = t; clearing?.cancel()
        clearing = Task { if (try? await Task.sleep(for: .seconds(1.5))) != nil { noticed = nil } }
    }

    private func slide(_ use: EdgeUse, _ mm: Double, _ length: Double) {
        let keys = ModifierSet(flags: CGEventSource.flagsState(.hidSystemState).rawValue), isFine = keys.isSuperset(of: [.shift, .option])
        let percent = isFine ? 1 : model.config.displays.stepPercent
        let step = use.stepLength.map { $0 / settings.sensitivity } ?? SlideSteps.levelStep(percent: percent, edge: length, sensitivity: settings.sensitivity, isFine: isFine)
        let n = steps.move(mm, step: step)
        guard n != 0 else { return }
        let up = n > 0, times = abs(n)
        switch use {
        case .off: return
        case .brightness: model.displays.slideBrightness(n, percent: percent)
        case .volume: model.displays.slideVolume(n, percent: percent)
        case .keyboardLight: model.displays.slideKeyboardLight(n, percent: percent)
        case .zoom: for _ in 0..<times { runner.run(up ? .zoomIn : .zoomOut) }
        case .scrub: for _ in 0..<times { runner.run(.key(KeyCombo(keyCode: up ? 124 : 123, modifiers: 0, label: "")), button: -3, trigger: .dragLeft) }
        case .tracks: runner.run(up ? .nextTrack : .previousTrack)
        case .apps: for _ in 0..<times { runner.switchApps(forward: up) }
        }
        if settings.ticks { reader.tick() }
    }

    private func hold() {
        if settings.holdsPointer { CGAssociateMouseAndMouseCursorPosition(0); isHeld = true }
        watch?.invalidate()
        // The pointer must never stay stuck, whatever happens to the trackpad.
        let t = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in MainActor.assumeIsolated { guard let self, self.reader.isStale || !self.reader.isReading else { return }; self.reader.endStale(); self.end() } }
        RunLoop.main.add(t, forMode: .common); watch = t
    }
    private func end() {
        watch?.invalidate(); watch = nil
        if isHeld { isHeld = false; CGAssociateMouseAndMouseCursorPosition(1) }
        if let e = sliding { sliding = nil; if settings[e] == .apps { runner.endSwitchingApps() } }
    }
}

enum TitleBar {
    /// The pointer is over the top strip of a window.
    static var isUnderPointer: Bool {
        guard let p = CGEvent(source: nil)?.location, let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        for w in list where w[kCGWindowLayer as String] as? Int == 0 {
            guard let b = (w[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), b.width > 100, b.contains(p) else { continue }
            return p.y - b.minY <= 38
        }
        return false
    }
}

extension PadEdge {
    var title: String { switch self { case .left: L("Left edge"); case .right: L("Right edge"); case .top: L("Top edge"); case .bottom: L("Bottom edge") } }
}
extension PadCorner {
    var title: String { switch self { case .topLeft: L("Top left corner"); case .topRight: L("Top right corner"); case .bottomLeft: L("Bottom left corner"); case .bottomRight: L("Bottom right corner") } }
}
extension EdgeUse {
    var title: String {
        switch self { case .off: L("Nothing"); case .brightness: L("Brightness"); case .volume: L("Volume"); case .keyboardLight: L("Keyboard light"); case .zoom: L("Zoom"); case .scrub: L("Move through a video"); case .tracks: L("Change track"); case .apps: L("Switch apps") }
    }
    var symbol: String {
        switch self { case .off: "nosign"; case .brightness: "sun.max.fill"; case .volume: "speaker.wave.2.fill"; case .keyboardLight: "light.max"; case .zoom: "plus.magnifyingglass"; case .scrub: "playhead.and.trim"; case .tracks: "forward.fill"; case .apps: "square.stack.3d.up.fill" }
    }
}
