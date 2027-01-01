import Carbon.HIToolbox
import Foundation
import Testing
@testable import ScurryCore

@Suite struct ScrollTests {
    func run(_ s: inout SmoothScroller, hz: Double) -> [Int] {
        var out: [Int] = []
        while s.isActive && out.count < 5000 { out.append(s.step(dt: 1 / hz).dy) }
        return out
    }
    @Test(arguments: [0.06, 0.2, 0.38], [60.0, 120.0, 240.0])
    func travelsExactDistanceWithoutOvershootOrStutter(glide: Double, hz: Double) {
        for distance in [1.0, 36, -90, 1000] {
            var s = SmoothScroller(); s.glide = glide
            s.add(dx: 0, dy: distance)
            let frames = run(&s, hz: hz)
            #expect(frames.reduce(0, +) == Int(distance))
            #expect(frames.allSatisfy { Double($0) * distance >= 0 })
            #expect(Double(frames.count) / hz < 3)
            // Once past its fastest point, every frame moves until it stops. Motion that never
            // reaches a pixel a frame has unavoidable gaps, so it is left out.
            if frames.map(abs).max()! >= 2 {
                let peak = frames.firstIndex(of: distance > 0 ? frames.max()! : frames.min()!)!
                #expect(!frames[peak...].dropLast().contains(0))
            }
        }
    }
    @Test func startsGentlyThenAccelerates() {
        var s = SmoothScroller(); s.add(dx: 0, dy: 300)
        let f = run(&s, hz: 120)
        #expect(f[0] < f.max()! / 2)
    }
    @Test func notchesBlendIntoSteadyMotion() {
        var s = SmoothScroller(); s.glide = WheelTuner.glide(ScrollSettings().smoothness)
        var f: [Int] = []
        for i in 0..<120 { if i % 12 == 0 { s.add(dx: 0, dy: 60) }; f.append(s.step(dt: 1 / 120).dy) }
        let steady = f[60...]
        #expect(Double(steady.min()!) > 0.5 * Double(steady.max()!))
    }
    @Test func changingGlideMidwayNeverOvershoots() {
        var s = SmoothScroller(), total = 0
        for i in 0..<400 { if i < 40, i % 5 == 0 { s.add(dx: 0, dy: 50); s.glide = i % 10 == 0 ? 0.4 : 0.06 }; let d = s.step(dt: 1 / 120).dy; #expect(d >= 0); total += d }
        #expect(total == 400)
    }
    @Test func reversingDropsOldMotion() {
        var s = SmoothScroller(); s.add(dx: 0, dy: 500); _ = s.step(dt: 1 / 120)
        s.add(dx: 0, dy: -30)
        #expect(run(&s, hz: 120).reduce(0, +) == -30)
    }
    @Test func autoAdjustRewardsQuickFlicks() {
        func last(gap: Double, _ settings: ScrollSettings) -> (pixelsPerLine: Double, glide: Double) {
            var t = WheelTuner(), r = (pixelsPerLine: 0.0, glide: 0.0)
            for i in 0..<12 { r = t.notch(lines: 1, at: Double(i) * gap, settings: settings) }
            return r
        }
        let slow = last(gap: 0.5, ScrollSettings()), quick = last(gap: 0.03, ScrollSettings())
        #expect(quick.pixelsPerLine > slow.pixelsPerLine * 1.8); #expect(quick.glide > slow.glide)
        let fixed = ScrollPreset.precise.settings
        #expect(last(gap: 0.5, fixed) == last(gap: 0.03, fixed))
    }
    @Test func presetsAndOlderFiles() throws {
        for p in ScrollPreset.allCases {
            var old = ScrollSettings(); old.reverse = true
            #expect(ScrollPreset.matching(p.applied(to: old)) == p); #expect(p.applied(to: old).reverse)
        }
        let old = try JSONDecoder().decode(ScrollSettings.self, from: Data(#"{"smooth":true,"reverse":true,"speed":1,"smoothness":0.4}"#.utf8))
        #expect(ScrollPreset.matching(old) == .trackpad); #expect(old.reverse)
    }
    @Test func dragSets() {
        for d in DragSet.allCases { #expect(DragSet.matching(d.actions) == d) }
        #expect(DragSet.matching([.click: .system(.back), .dragLeft: .disabled]) == .off)
        #expect(DragSet.matching([.dragLeft: .system(.copy)]) == nil)
    }
    @Test func pointerSpeedMultiples() {
        #expect(PointerGain.speed(1) == 3)
        #expect(PointerGain.speed(2) == 7)
        for m in [0.3, 0.5, 1, 2.5, 5] { #expect(abs(PointerGain.multiple(PointerGain.speed(m)) - m) < 1e-9) }
        #expect(PointerGain.speed(PointerGain.range.lowerBound) > 0)
    }
    @Test func settingDragsKeepsClicks() {
        var p = AppConfig().defaultProfile
        p.setDrags(.media, button: 3); p.setDrags(.pages, button: 3)
        let three = Dictionary(uniqueKeysWithValues: p.mappings.filter { $0.button == 3 }.map { ($0.trigger, $0.action) })
        #expect(DragSet.matching(three) == .pages)
        #expect(three[.click] == .system(.back))
        #expect(p.mappings.filter { $0.button == 4 } == AppConfig().defaultProfile.mappings.filter { $0.button == 4 }.enumerated().map { i, m in var m = m; m.id = p.mappings.filter { $0.button == 4 }[i].id; return m })
    }
    @Test func middleOnlyMouse() throws {
        var c = AppConfig()
        // Files saved before this setting existed must still load.
        let old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(c)) as? [String: Any]
        #expect(old?["middleOnly"] == nil)
        #expect(c.hasSideButtons)
        c.setSideButtons(false)
        #expect(DragSet.matching(c.resolved(for: nil).buttons[2] ?? [:]) == .pages)
        #expect(try JSONDecoder().decode(AppConfig.self, from: JSONEncoder().encode(c)) == c)
        // Switching back and forth keeps whatever the middle button was given.
        c.defaultProfile.mappings.removeAll { $0.button == 2 }
        c.defaultProfile.mappings.append(Mapping(button: 2, trigger: .click, action: .system(.mute)))
        c.setSideButtons(true); c.setSideButtons(false)
        #expect(c.resolved(for: nil).buttons[2] == [.click: .system(.mute)])
    }
}

@Suite struct ButtonTests {
    @Test func clickFiresImmediatelyWithoutDoubleClickMapping() {
        var r = ButtonRecognizer(available: [.click, .dragLeft])
        #expect(r.down(at: 0).isEmpty)
        #expect(r.up(at: 0.1) == [.trigger(.click)])
        #expect(r.isIdle)
    }
    @Test func unmappedClickIsReplayed() {
        var r = ButtonRecognizer(available: [.dragUp])
        _ = r.down(at: 0)
        #expect(r.up(at: 0.1) == [.replayClick])
    }
    @Test func doubleClickAndTimeout() {
        var r = ButtonRecognizer(available: [.click, .doubleClick])
        _ = r.down(at: 0); #expect(r.up(at: 0.1).isEmpty)
        #expect(r.down(at: 0.2) == [.trigger(.doubleClick)])
        #expect(r.up(at: 0.3).isEmpty); #expect(r.isIdle)
        _ = r.down(at: 1); _ = r.up(at: 1.1)
        #expect(r.fire(at: 1.2).isEmpty)
        #expect(r.fire(at: 1.36) == [.trigger(.click)]); #expect(r.isIdle)
    }
    @Test func holdSuppressesClick() {
        var r = ButtonRecognizer(available: [.click, .hold])
        _ = r.down(at: 0)
        #expect(r.fire(at: 0.35) == [.trigger(.hold)])
        #expect(r.up(at: 0.5).isEmpty); #expect(r.isIdle)
    }
    private func pressed(_ actions: [Trigger: Action], _ timing: GestureTiming = GestureTiming()) -> ButtonRecognizer {
        var r = ButtonRecognizer(actions: actions, timing: timing); _ = r.down(at: 0); return r
    }
    @Test func snappingFiresOncePerDrag() {
        for a in [Action.snap(.leftHalf), .system(.back), .system(.nextTrack), .system(.nextTab), .key(KeyCombo(keyCode: 0, modifiers: 0, label: "A"))] {
            var r = pressed([.click: .disabled, .dragLeft: a, .dragDown: a])
            #expect(r.moved(dx: -30, dy: 5).isEmpty)
            #expect(r.moved(dx: -30, dy: 5) == [.trigger(.dragLeft)])
            #expect(r.moved(dx: -300, dy: 0).isEmpty)
            #expect(r.up(at: 1).isEmpty && r.isIdle)
            _ = r.down(at: 2)
            #expect(r.moved(dx: 0, dy: 60) == [.trigger(.dragDown)])
        }
    }
    @Test func volumeFollowsTheDragBothWays() {
        var r = pressed(DragSet.media.actions)
        #expect(r.moved(dx: 0, dy: -40) == [.trigger(.dragUp)])
        #expect(r.moved(dx: 0, dy: -24).isEmpty)
        #expect(r.moved(dx: 50, dy: -1) == [.trigger(.dragUp)])
        // One long drag covers all 16 volume steps.
        var steps = 0
        for _ in 0..<400 { steps += r.moved(dx: 0, dy: -1).count }
        #expect(steps == 16)
        #expect(r.moved(dx: 0, dy: 75) == Array(repeating: .trigger(.dragDown), count: 3))
        #expect(r.up(at: 5).isEmpty && r.isIdle)
    }
    @Test func draggingBackOnlyRepeatsWhatRepeats() {
        var r = pressed([.dragUp: .system(.volumeUp), .dragDown: .snap(.center)])
        #expect(r.moved(dx: 0, dy: -40) == [.trigger(.dragUp)])
        #expect(r.moved(dx: 0, dy: 200).isEmpty)
    }
    @Test func holdAndScroll() throws {
        var r = pressed([.click: .system(.back), .scrollUp: .system(.volumeUp), .scrollDown: .system(.volumeDown)])
        #expect(r.scrolled(1, at: 0.1) == [.trigger(.scrollUp)])
        #expect(r.scrolled(3, at: 0.2) == [.trigger(.scrollUp)])
        #expect(r.scrolled(-1, at: 0.3) == [.trigger(.scrollDown)])
        // A small movement while turning the wheel isn't a drag, and there's no click or hold afterwards.
        #expect(r.moved(dx: 200, dy: 0).isEmpty && r.deadline == nil)
        #expect(r.up(at: 1).isEmpty && r.isIdle)
    }
    @Test func finelySteppedWheelsAddUp() {
        var r = pressed(WheelSet.volume.actions)
        var steps = 0
        for i in 0..<41 { steps += r.scrolled(0.25, at: 0.1 + Double(i) * 0.01)?.count ?? 0 }
        #expect(steps == 11)
    }
    @Test func wheelActsOncePerTurnForOneOffActions() {
        var r = pressed([.scrollUp: .system(.missionControl)])
        #expect(r.scrolled(1, at: 0.1) == [.trigger(.scrollUp)])
        for i in 1..<9 { #expect(r.scrolled(1, at: 0.1 + Double(i) * 0.05) == []) }
        #expect(r.scrolled(1, at: 1.2) == [.trigger(.scrollUp)])
        #expect(r.scrolled(-1, at: 1.3) == [])
    }
    @Test func wheelStillScrollsWithoutAWheelAction() {
        for actions in [[Trigger.click: Action.system(.back)], [.click: .system(.back), .scrollUp: .disabled, .scrollDown: .disabled]] {
            var r = pressed(actions)
            #expect(r.scrolled(1, at: 0.1) == nil)
            #expect(r.up(at: 0.2) == [.trigger(.click)])
        }
        var idle = ButtonRecognizer(actions: WheelSet.volume.actions, timing: GestureTiming())
        #expect(idle.scrolled(1, at: 0) == nil)
    }
    @Test func twoButtonsTogether() {
        var r = pressed([.click: .system(.back), .withButton5: .system(.copy)])
        #expect(r.joined(by: 2) == nil)
        #expect(r.joined(by: 4) == [.trigger(.withButton5)])
        #expect(r.joined(by: 4) == nil)
        #expect(r.up(at: 1).isEmpty && r.isIdle)
    }
    @Test func tiltingTheWheel() {
        var t = TiltRecognizer()
        #expect(t.tilted(1, at: 0, actions: [:]) == nil)
        let actions: [Trigger: Action] = [.tiltLeft: .system(.back)]
        #expect(t.tilted(1, at: 0, actions: actions) == .some(.some(.system(.back))))
        // Mice keep sending events while the wheel is held over.
        #expect(t.tilted(1, at: 0.1, actions: actions) == .some(nil))
        #expect(t.tilted(-1, at: 0.2, actions: actions) == nil)
    }
    @Test func timingIsAdjustable() {
        var g = GestureSettings()
        g.dragDistance = 1; g.holdTime = 9; g.doubleClickTime = 0
        #expect(g.dragDistance == 10 && g.holdTime == 1 && g.doubleClickTime == 0.15)
        g.dragDistance = 900; g.holdTime = 0; g.doubleClickTime = .nan
        #expect(g.dragDistance == 150 && g.holdTime == 0.15 && g.doubleClickTime == 0.25)
        var timing = GestureTiming(); timing.drag = 10; timing.hold = 0.15; timing.doubleClick = 0.5
        var r = pressed([.dragLeft: .snap(.leftHalf), .hold: .system(.copy), .doubleClick: .system(.paste)], timing)
        #expect(r.deadline == 0.15)
        #expect(r.moved(dx: -9, dy: 0).isEmpty)
        #expect(r.moved(dx: -1, dy: 0) == [.trigger(.dragLeft)])
        _ = r.up(at: 1); _ = r.down(at: 2); _ = r.up(at: 2.1)
        #expect(r.down(at: 2.5) == [.trigger(.doubleClick)])
    }
}

@Suite struct ConfigTests {
    @Test func appProfileOverridesAndInherits() {
        var c = AppConfig()
        c.appProfiles = [Profile(name: "X", bundleID: "x", mappings: [Mapping(button: 3, trigger: .click, action: .disabled)])]
        let r = c.resolved(for: "x")
        #expect(r.buttons[3]?[.click] == .disabled)
        #expect(r.buttons[4]?[.click] == .system(.forward))
        #expect(c.resolved(for: "y") == c.resolved(for: nil))
    }
    @Test func leftAndRightCannotBeRemapped() {
        var c = AppConfig(); c.defaultProfile.mappings = [Mapping(button: 0, trigger: .click, action: .disabled)]
        #expect(c.resolved(for: nil).buttons.isEmpty)
    }
    @Test func appGetsAButtonBack() {
        var c = AppConfig()
        c.defaultProfile.mappings.append(Mapping(button: 2, trigger: .dragLeft, action: .system(.spaceRight)))
        var p = Profile(name: "Blender", bundleID: "b", mappings: [Mapping(button: 2, trigger: .hold, action: .disabled)])
        p.set([.click: .passThrough], button: 2)
        c.appProfiles = [p]
        #expect(p.mappings.count == 1)
        #expect(c.resolved(for: "b").buttons[2] == nil)
        #expect(c.resolved(for: "b").buttons[3] != nil)
        #expect(c.resolved(for: nil).buttons[2]?[.dragLeft] == .system(.spaceRight))
        // Choosing another action takes the button over again, and clearing it goes back to All apps.
        c.appProfiles[0].set([.hold: .system(.copy)], button: 2)
        #expect(c.resolved(for: "b").buttons[2] == [.dragLeft: .system(.spaceRight), .hold: .system(.copy)])
        c.appProfiles[0].set([.hold: nil], button: 2)
        #expect(c.appProfiles[0].mappings.isEmpty)
    }
    @Test func turnedOffInOneApp() {
        var c = AppConfig(); c.defaultProfile.scroll?.reverse = true
        c.appProfiles = [Profile(name: "X", bundleID: "x", scroll: ScrollPreset.fast.settings, mappings: [Mapping(button: 2, trigger: .click, action: .disabled)])]
        c.appProfiles[0].isOff = true
        let r = c.resolved(for: "x")
        #expect(r.buttons.isEmpty && !r.scroll.smooth && !r.scroll.reverse && r.scroll.speed == 1)
        #expect(c.resolved(for: nil).scroll.reverse)
        c.appProfiles[0].isOff = false
        #expect(c.resolved(for: "x").scroll.speed == 2)
    }
    @Test func gestureFeelAndTilts() throws {
        var c = AppConfig()
        #expect(c.resolved(for: nil).timing == { var t = GestureTiming(); t.guide = GestureTiming.guideTime; return t }())
        #expect(!String(decoding: try JSONEncoder.pretty.encode(c), as: UTF8.self).contains("gestures"))
        c.gestures = GestureSettings(); c.gestures?.dragDistance = 80; c.gestures?.holdTime = 0.6; c.gestures?.doubleClickTime = 0.4
        c.defaultProfile.mappings.append(Mapping(button: 2, trigger: .tiltLeft, action: .system(.back)))
        let r = try JSONDecoder().decode(AppConfig.self, from: JSONEncoder.pretty.encode(c)).resolved(for: nil)
        #expect(r.timing.drag == 80 && r.timing.hold == 0.6 && r.timing.doubleClick == 0.4)
        // Tilting alone leaves pressing the wheel to the app.
        #expect(r.tilts == [.tiltLeft: .system(.back)] && r.buttons[2] == nil)
        let odd = try JSONDecoder().decode(GestureSettings.self, from: Data(#"{"dragDistance": -5}"#.utf8))
        #expect(odd.dragDistance == 10 && odd.holdTime == 0.35 && odd.doubleClickTime == 0.25)
        #expect(WheelSet.matching(AppConfig().resolved(for: nil).buttons[3]!) == .volume)
    }
    @Test func filesFromBeforeTheseSettingsLoad() throws {
        var c = AppConfig(); c.appProfiles = [Profile(name: "X", bundleID: "x", mappings: [Mapping(button: 3, trigger: .click, action: .system(.screenshot))])]
        let data = try JSONEncoder.pretty.encode(c)
        #expect(!String(decoding: data, as: UTF8.self).contains("turnedOff"))
        #expect(try JSONDecoder().decode(AppConfig.self, from: data) == c)
        c.appProfiles[0].isOff = true; c.appProfiles[0].set([.click: .passThrough], button: 3)
        #expect(try JSONDecoder().decode(AppConfig.self, from: JSONEncoder.pretty.encode(c)) == c)
    }
    @Test func roundTripAndDamagedFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ConfigStore(url: dir.appendingPathComponent("config.json"))
        var c = AppConfig()
        c.defaultProfile.mappings.append(Mapping(button: 5, trigger: .hold, action: .macro([MacroStep(action: .openApp(path: "/a"))])))
        try store.save(c); #expect(store.load() == c)
        try Data("{".utf8).write(to: store.url)
        #expect(store.load().appProfiles.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).contains { $0.contains("damaged") })
    }
}

@Suite struct SnapTests {
    let a = CGRect(x: 0, y: 25, width: 1000, height: 800), b = CGRect(x: 1000, y: 0, width: 2000, height: 1000)
    @Test func geometry() {
        let onB = CGRect(x: 1200, y: 100, width: 400, height: 300)
        #expect(SnapGeometry.frame(.rightHalf, window: onB, screens: [a, b]) == CGRect(x: 2000, y: 0, width: 1000, height: 1000))
        #expect(SnapGeometry.frame(.nextDisplay, window: onB, screens: [a, b]) == CGRect(x: 100, y: 105, width: 200, height: 240))
        #expect(SnapGeometry.frame(.maximize, window: onB, screens: []) == nil)
        #expect(SnapGeometry.flip(CGRect(x: 0, y: 0, width: 10, height: 90), primaryHeight: 100).minY == 10)
    }
}

@Suite struct ScrollPhaseTests {
    /// Runs one flick of the wheel through the real scroller and collects what apps would be told.
    @Test func wheelReadsLikeAFinger() {
        var s = SmoothScroller(), p = ScrollPhases(), out: [ScrollPhases.Phase] = [], sent = 0, sinceNotch = 0.0
        for frame in 0..<400 {
            if [0, 5, 10, 40].contains(frame) { s.add(dx: 0, dy: 60); sinceNotch = 0 }
            let d = s.step(dt: 1.0 / 60).dy
            for phase in p.frame(moved: d != 0, active: s.isActive, sinceNotch: sinceNotch) { out.append(phase); if phase.carriesMotion { sent += d } }
            sinceNotch += 1.0 / 60
        }
        #expect(p.isIdle)
        #expect(sent == 240)
        // Every touch that begins also ends, and coasting only follows a lifted finger.
        #expect(out.filter { $0 == .began }.count == out.filter { $0 == .ended }.count)
        #expect(out.filter { $0 == .coastBegan }.count == out.filter { $0 == .coastEnded }.count)
        #expect(out.first == .began && out.contains(.coastBegan))
        for (a, b) in zip(out, out.dropFirst()) where b == .coastBegan { #expect(a == .ended) }
    }
    @Test func stoppingClosesTheGesture() {
        var p = ScrollPhases()
        #expect(p.cancel().isEmpty)
        _ = p.frame(moved: true, active: true, sinceNotch: 0)
        #expect(p.cancel() == [.ended]); #expect(p.isIdle)
    }
}

@Suite(.serialized) struct KeyLayoutTests {
    /// The layouts that come with macOS, read without switching to them.
    @MainActor static func layout(_ name: String) throws -> KeyLayout {
        let filter = [kTISPropertyInputSourceID as String: "com.apple.keylayout." + name] as CFDictionary
        let list = try #require(TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource])
        let data = try #require(TISGetInputSourceProperty(list[0], kTISPropertyUnicodeKeyLayoutData))
        return KeyLayout(data: Unmanaged<CFData>.fromOpaque(data).takeUnretainedValue() as Data, keyboardType: 40)
    }
    @Test @MainActor func lettersAreFoundOnEveryLayout() throws {
        // Key positions for z, w, q, c, v, t.
        let expected: [String: [UInt16]] = [
            "US": [6, 13, 12, 8, 9, 17], "British": [6, 13, 12, 8, 9, 17], "German": [16, 13, 12, 8, 9, 17], "French": [13, 6, 0, 8, 9, 17],
            "Spanish-ISO": [6, 13, 12, 8, 9, 17], "Dvorak": [44, 43, 7, 34, 47, 40], "DVORAK-QWERTYCMD": [6, 13, 12, 8, 9, 17], "Russian": [6, 13, 12, 8, 9, 17]]
        for (name, keys) in expected {
            let l = try Self.layout(name)
            #expect("zwqcvt".map { l.stroke(for: $0) } == keys.map { KeyStroke(keyCode: $0) }, "\(name)")
        }
    }
    @Test @MainActor func everyBuiltInShortcutHasAKey() throws {
        for name in ["US", "British", "German", "French", "Spanish", "Spanish-ISO", "Dvorak"] {
            let l = try Self.layout(name)
            var shortcuts = SystemAction.allCases.compactMap(\.shortcut)
            for style in [Navigation.brackets] + Navigation.styles.values { if case .keys(let b, let f) = style { shortcuts += [b, f] } }
            for s in shortcuts { if case .character(let c) = s.key { #expect(l.stroke(for: c) != nil, "\(c) on \(name)") } }
        }
    }
    @Test @MainActor func bracketsAndMinus() throws {
        #expect(try Self.layout("US").stroke(for: "[") == KeyStroke(keyCode: 33))
        #expect(try Self.layout("Dvorak").stroke(for: "[") == KeyStroke(keyCode: 27))
        #expect(try Self.layout("German").stroke(for: "[") == KeyStroke(keyCode: 23, modifiers: KeyModifier.option))
        #expect(try Self.layout("German").stroke(for: "-") == KeyStroke(keyCode: 44))
    }
    @Test func screenshots() {
        #expect(SystemAction.screenshot.shortcut == Shortcut(.position(21), KeyModifier.command, KeyModifier.shift))
        #expect(SystemAction.screenshotToolbar.shortcut == Shortcut(.position(23), KeyModifier.command, KeyModifier.shift))
    }
    @Test func backAndForwardByApp() {
        #expect(Navigation.style(for: "com.google.Chrome") == .mouseButtons)
        #expect(Navigation.style(for: "com.microsoft.VSCode") == Navigation.editor)
        for app in ["com.apple.Notes", "com.microsoft.Word"] { #expect(Navigation.style(for: app) == Navigation.none) }
        for app in ["com.apple.Safari", "com.apple.finder", "unknown", nil] { #expect(Navigation.style(for: app) == Navigation.brackets) }
    }
}

@Suite struct MacroTests {
    final class Log: @unchecked Sendable {
        private let lock = NSLock(); private var list: [Action] = []
        func add(_ a: Action) { lock.withLock { list.append(a) } }
        var actions: [Action] { lock.withLock { list } }
    }
    let copy = Action.system(.copy), paste = Action.system(.paste)
    private func wait(_ done: () -> Bool) async throws { for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(10)) } }

    @Test func playsInOrderThenFinishes() async throws {
        let log = Log(), player = MacroPlayer { log.add($0) }
        #expect(player.handle(.macro([MacroStep(action: copy, delayMs: 5), MacroStep(action: paste, delayMs: 0)]), button: 3, trigger: .click))
        try await wait { !player.isPlaying }
        #expect(log.actions == [copy, paste] && !player.isPlaying)
    }
    @Test func otherButtonsCarryOnAndTheSameOneStopsIt() async throws {
        let log = Log(), player = MacroPlayer { log.add($0) }
        let long = Action.macro([MacroStep(action: copy, delayMs: 1000), MacroStep(action: paste)])
        #expect(player.handle(long, button: 3, trigger: .click))
        try await wait { !log.actions.isEmpty }
        #expect(!player.handle(.system(.back), button: 4, trigger: .click) && player.isPlaying)
        #expect(player.handle(long, button: 3, trigger: .click) && !player.isPlaying)
        try await Task.sleep(for: .milliseconds(1300))
        #expect(log.actions == [copy])
    }
    @Test func aDifferentGestureOnTheButtonStopsItAndRuns() {
        let player = MacroPlayer { _ in }
        #expect(player.handle(.macro([MacroStep(action: copy, delayMs: 10_000)]), button: 3, trigger: .click))
        #expect(!player.handle(.system(.back), button: 3, trigger: .hold) && !player.isPlaying)
    }
    @Test func pauseStopsItMidWait() async throws {
        let log = Log(), player = MacroPlayer { log.add($0) }
        #expect(player.handle(.macro([MacroStep(action: copy, delayMs: 1000), MacroStep(action: paste)]), button: 3, trigger: .click))
        try await wait { !log.actions.isEmpty }
        player.stopAll()
        try await Task.sleep(for: .milliseconds(1300))
        #expect(log.actions == [copy] && !player.isPlaying)
    }
}

@Suite struct SystemShortcutTests {
    private func entry(_ on: Bool, _ p: [Int]? = nil, type: String = "standard") -> [String: Any] {
        var e: [String: Any] = ["enabled": on]
        if let p { e["value"] = ["type": type, "parameters": p] as [String: Any] }
        return e
    }
    @Test func unchangedShortcutsUseTheUsualKeys() {
        let all: [SystemAction] = [.missionControl, .appExpose, .showDesktop, .spotlight, .spaceLeft, .spaceRight, .screenshot, .screenshotToolbar, .lookUp]
        for a in all {
            #expect(SystemShortcuts.state(of: a, saved: [:]) == .on(a.shortcut!))
            // Saved as on, without saying which keys.
            #expect(SystemShortcuts.state(of: a, saved: ["\(SystemShortcuts.id(for: a)!)": entry(true)]) == .on(a.shortcut!))
        }
        for a in SystemAction.allCases where !all.contains(a) { #expect(SystemShortcuts.state(of: a, saved: [:]) == nil) }
    }
    @Test func changedShortcutsAreFollowed() {
        // Spotlight moved to Option-Space, and Mission Control to Control-Command-M.
        let saved: [String: Any] = ["64": entry(true, [32, 49, 524_288]), "32": entry(true, [109, 46, 1_310_720]), "36": entry(true, [109, 65535, 1_048_576])]
        #expect(SystemShortcuts.state(of: .spotlight, saved: saved) == .on(Shortcut(.position(49), KeyModifier.option)))
        #expect(SystemShortcuts.state(of: .missionControl, saved: saved) == .on(Shortcut(.position(46), KeyModifier.control, KeyModifier.command)))
        #expect(SystemShortcuts.state(of: .showDesktop, saved: saved) == .on(Shortcut(.character("m"), KeyModifier.command)))
    }
    @Test func turnedOffOrUnusable() {
        #expect(SystemShortcuts.state(of: .spotlight, saved: ["64": entry(false, [32, 49, 1_048_576])]) == .unavailable)
        #expect(SystemShortcuts.state(of: .spotlight, saved: ["64": entry(false)]) == .unavailable)
        for bad in [[65535, 65535, 0], [1, 2], [32, 49, -1]] { #expect(SystemShortcuts.state(of: .spotlight, saved: ["64": entry(true, bad)]) == .unavailable) }
        #expect(SystemShortcuts.state(of: .spotlight, saved: ["64": entry(true, [524_288, 524_288, 0], type: "modifier")]) == .unavailable)
    }
}

@Suite struct SavedDataTests {
    @Test func nothingIsLeftBehind() throws {
        let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let domain = "scurry.test." + UUID().uuidString, folder = root.appendingPathComponent("Scurry"), other = root.appendingPathComponent("Other")
        try fm.createDirectory(at: other, withIntermediateDirectories: true)
        let store = ConfigStore(url: folder.appendingPathComponent("config.json"))
        try store.save(AppConfig())
        try Data("{".utf8).write(to: store.url); _ = store.load()
        let defaults = try #require(UserDefaults(suiteName: domain))
        defaults.set(true, forKey: "finishedGuide"); defaults.synchronize()

        let saved = SavedData(folder: folder, domain: domain)
        try saved.removeFolder(); saved.removePreferences()
        #expect(!fm.fileExists(atPath: folder.path) && fm.fileExists(atPath: other.path))
        // Asked from another process, because this one keeps its own copy until it ends.
        let read = Process()
        read.executableURL = URL(fileURLWithPath: "/usr/bin/defaults"); read.arguments = ["read", domain]
        read.standardError = FileHandle.nullDevice; read.standardOutput = FileHandle.nullDevice
        try read.run(); read.waitUntilExit()
        #expect(read.terminationStatus != 0)
        #expect(!fm.fileExists(atPath: fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/\(domain).plist").path))
        // Removing twice is fine.
        try saved.removeFolder()
    }
}

@Suite struct ModifierTests {
    @Test func flagsConvertBothWays() {
        // Caps Lock and Fn are ignored.
        #expect(ModifierSet(flags: 0x810000 | KeyModifier.option | KeyModifier.command) == [.option, .command])
        #expect(ModifierSet([.shift, .control]).flags == KeyModifier.shift | KeyModifier.control)
        for k in ModifierKey.allCases { #expect(ModifierSet(flags: k.set.flags) == k.set) }
    }
    @Test func wheelKeys() throws {
        var k = WheelKeys(), s = ScrollSettings()
        s.speed = 1
        #expect(k.plan(held: [], settings: s) == WheelPlan(settings: s))
        #expect(k.plan(held: .shift, settings: s)?.sideways == true)
        // Control is left to macOS until it's given a job.
        #expect(k.plan(held: .control, settings: s) == nil && k.plan(held: [.control, .shift], settings: s) == nil)
        // A key nobody uses stays with the app.
        #expect(k.plan(held: .command, settings: s) == WheelPlan(settings: s))
        k[.zoom] = .command; k[.fast] = .option; k[.precise] = .control
        #expect(k.plan(held: .command, settings: s)?.zooms == true && k.plan(held: .command, settings: s)?.used == .command)
        #expect(k.plan(held: .option, settings: s)?.settings.speed == 3)
        let precise = try #require(k.plan(held: .control, settings: s))
        #expect(precise.settings.speed < 0.5 && !precise.settings.adaptive)
        let both = try #require(k.plan(held: [.option, .shift], settings: s))
        #expect(both.sideways && both.settings.speed == 3 && both.used == [.option, .shift])
        // One key, one job.
        k[.precise] = .command
        #expect(k[.zoom] == nil && k[.precise] == .command)
        k[.sideways] = nil
        let saved = try JSONDecoder().decode(WheelKeys.self, from: JSONEncoder().encode(k))
        #expect(saved == k && saved[.sideways] == nil)
    }
    @Test func buttonsWithKeysHeld() throws {
        var c = AppConfig()
        c.defaultProfile.set([.click: .system(.copy), .tiltLeft: .system(.undo)], button: 3, held: .option)
        c.defaultProfile.set([.click: .system(.paste)], button: 2, held: .option)
        c.defaultProfile.set([.tiltLeft: .system(.undo)], button: 2, held: .option)
        c = try JSONDecoder().decode(AppConfig.self, from: JSONEncoder.pretty.encode(c))
        let r = c.resolved(for: nil)
        #expect(r.actions(for: 3, held: [])?[.click] == .system(.back))
        #expect(r.actions(for: 3, held: .option)?[.click] == .system(.copy))
        // Anything not changed carries over, and other keys make no difference.
        #expect(r.actions(for: 3, held: .option)?[.dragUp] == .system(.missionControl))
        #expect(r.actions(for: 3, held: [.option, .command])?[.click] == .system(.back))
        // A button that's only used with a key is left alone without it.
        #expect(r.actions(for: 2, held: []) == nil && r.actions(for: 2, held: .option) == [.click: .system(.paste)])
        #expect(r.tiltActions(held: []).isEmpty && r.tiltActions(held: .option) == [.tiltLeft: .system(.undo)])
        // Changing one layer leaves the other.
        c.defaultProfile.set([.click: nil], button: 3, held: .option)
        #expect(c.defaultProfile.actions(for: 3)[.click] == .system(.back) && c.defaultProfile.actions(for: 3, held: .option)[.click] == nil)
        var p = Profile(name: "X", bundleID: "x"); p.set([.click: .passThrough], button: 2); c.appProfiles = [p]
        #expect(c.resolved(for: "x").actions(for: 2, held: .option) == nil)
    }
    @Test func olderFilesLoadWithTheUsualSettings() throws {
        let text = String(decoding: try JSONEncoder.pretty.encode(AppConfig()), as: UTF8.self)
        for new in ["modifiers", "wheelKeys", "pointerMoves", "snapsPointed"] { #expect(!text.contains(new)) }
        let c = try JSONDecoder().decode(AppConfig.self, from: Data(text.utf8))
        #expect(c.holdsPointer && !c.snapsUnderPointer && c.wheelKeys == nil)
        var d = c; d.holdsPointer = false; d.snapsUnderPointer = true; d.wheelKeys = WheelKeys()
        #expect(try JSONDecoder().decode(AppConfig.self, from: JSONEncoder().encode(d)) == d)
    }
}

@Suite struct AppUnderPointerTests {
    let spots = [WindowSpot(frame: CGRect(x: 0, y: 0, width: 100, height: 100), layer: 20, app: "dock"),
                 WindowSpot(frame: CGRect(x: 0, y: 0, width: 50, height: 50), layer: 0, app: "front"),
                 WindowSpot(frame: CGRect(x: 0, y: 0, width: 80, height: 80), layer: 0, app: "back"),
                 WindowSpot(frame: CGRect(x: 0, y: 0, width: 100, height: 100), layer: -2_147_483_603, app: "finder")]
    @Test func findsTheVisibleWindow() {
        #expect(WindowSpot.app(at: CGPoint(x: 10, y: 10), in: spots) == "front")
        #expect(WindowSpot.app(at: CGPoint(x: 60, y: 60), in: spots) == "back")
        #expect(WindowSpot.app(at: CGPoint(x: 90, y: 90), in: spots) == nil)
    }
    @Test func scrollingFollowsThePointerAndShortcutsFollowTheFrontApp() {
        var c = AppConfig()
        c.appProfiles = [Profile(name: "Back", bundleID: "back", scroll: ScrollPreset.fast.settings, mappings: [Mapping(button: 3, trigger: .click, action: .system(.cut))])]
        var s = c.inputSettings(front: "front", flipped: true)
        #expect(s.scrollingNeedsApp && !s.buttonsNeedApp)
        #expect(s.scrolling(over: "back").scroll.speed == 2 && s.scrolling(over: "front").scroll.speed == 1 && s.scrolling(over: nil).scroll.speed == 1)
        // Cut would land in the front app, so the front app's own setting is used.
        #expect(s.actions(for: 3, held: [], over: "back")?[.click] == .system(.back))
        s = c.inputSettings(front: "back", flipped: true)
        #expect(s.scrolling(over: "front").scroll.speed == 1 && s.scrolling(over: nil).scroll.speed == 2)
        #expect(s.actions(for: 3, held: [], over: "front")?[.click] == .system(.cut))
    }
    @Test func anAppUnderThePointerKeepsItsButtons() {
        var c = AppConfig(), p = Profile(name: "Blender", bundleID: "blender"), off = Profile(name: "Off", bundleID: "off")
        p.set([.click: .passThrough], button: 3); off.isOff = true
        c.appProfiles = [p, off]
        let s = c.inputSettings(front: "front", flipped: true)
        #expect(s.buttonsNeedApp)
        #expect(s.actions(for: 3, held: [], over: "blender") == nil && s.actions(for: 4, held: [], over: "blender") != nil)
        #expect(s.actions(for: 4, held: [], over: "off") == nil && s.actions(for: 3, held: [], over: "front") != nil)
        #expect(!AppConfig().inputSettings(front: nil, flipped: true).scrollingNeedsApp)
    }
}

@Suite struct LostButtonsTests {
    @Test func noticesAButtonThatCameUpUnseen() {
        var l = LostButtons()
        #expect(l.check([3, 4]) { _ in true } == [])
        #expect(l.check([3, 4]) { $0 == 4 } == [3])
        #expect(l.check([4]) { _ in false } == [4])
    }
    @Test func believesMacOSOnlyOnceItHasSeenTheButton() {
        var l = LostButtons()
        for _ in 0..<3 { #expect(l.check([3]) { _ in false } == []) }
        #expect(l.check([3]) { _ in true } == [])
        #expect(l.check([3]) { _ in false } == [3])
    }
    @Test func aNewPressStartsAgain() {
        var l = LostButtons()
        _ = l.check([3]) { _ in true }
        #expect(l.check([]) { _ in false } == [])
        #expect(l.check([3]) { _ in false } == [])
    }
}

@Suite struct PointerHoldTests {
    final class Log { var events: [String] = [] }
    private func make() -> (PointerHold, Log) { let l = Log(); return (PointerHold(lock: { l.events.append("lock \(Int($0.x))") }, unlock: { l.events.append("free \(Int($0.x))") }), l) }
    let start = CGPoint(x: 5, y: 5)

    @Test func holdsFromThePressAndLetsGo() {
        let (h, l) = make()
        h.pressed(at: start); #expect(!h.isHeld)
        h.dragged(to: CGPoint(x: 45, y: 5), at: 1); h.dragged(to: start, at: 1.1)
        #expect(h.isHeld && l.events == ["lock 5"])
        // If the pointer slips, it's put back.
        h.dragged(to: CGPoint(x: 9, y: 5), at: 1.2)
        h.release(); h.release()
        #expect(!h.isHeld && l.events == ["lock 5", "lock 5", "free 5"])
    }
    @Test func letsGoWhenTheMouseGoesQuiet() {
        let (h, l) = make()
        h.pressed(at: start); h.dragged(to: start, at: 1)
        h.check(at: 3.9); #expect(h.isHeld)
        h.check(at: 4.1); #expect(!h.isHeld)
        // Carrying on with the same drag holds it again.
        h.dragged(to: start, at: 5); #expect(h.isHeld)
        h.release(); #expect(l.events.last == "free 5")
    }
    @Test func neverHoldsForLongerThanTheLimit() {
        let (h, _) = make()
        h.pressed(at: start)
        var held = 0.0
        for i in 0..<400 { let t = 1 + Double(i) * 0.1; h.dragged(to: start, at: t); h.check(at: t); if h.isHeld { held = t - 1 } }
        #expect(held <= PointerHold.limit && !h.isHeld)
        // A new press starts afresh.
        h.pressed(at: start); h.dragged(to: start, at: 100); #expect(h.isHeld)
    }
    @Test func aNewPressOrGoingAwayLetsGo() {
        var (h, l): (PointerHold?, Log) = make()
        h!.pressed(at: start); h!.dragged(to: start, at: 1); h!.pressed(at: CGPoint(x: 7, y: 7))
        #expect(l.events.last == "free 5")
        h!.dragged(to: start, at: 2); h = nil
        #expect(l.events.last == "free 7")
    }
    @Test func onlyDragsHoldThePointer() {
        var r = ButtonRecognizer(actions: [.click: .system(.back), .dragLeft: .snap(.leftHalf), .dragUp: .system(.volumeUp), .hold: .system(.copy)], timing: GestureTiming())
        _ = r.down(at: 0); _ = r.moved(dx: -30, dy: 0); #expect(!r.isDragging)
        _ = r.moved(dx: -30, dy: 0); #expect(r.isDragging)
        _ = r.up(at: 1); #expect(!r.isDragging)
        _ = r.down(at: 2); _ = r.moved(dx: 0, dy: -50); #expect(r.isDragging)
        _ = r.up(at: 3); _ = r.down(at: 4); _ = r.fire(at: 4.4); #expect(r.isDown && !r.isDragging)
    }
}

@Suite struct GestureGuideTests {
    private func recognizer(_ actions: [Trigger: Action], guide: Double? = 0.6) -> ButtonRecognizer {
        var t = GestureTiming(); t.guide = guide
        return ButtonRecognizer(actions: actions, timing: t)
    }
    private let usual: [Trigger: Action] = [.click: .system(.back), .dragLeft: .system(.forward), .dragRight: .system(.back)]

    @Test func holdingStillShowsItAndLettingGoDoesNothing() {
        var r = recognizer(usual)
        _ = r.down(at: 0)
        #expect(r.deadline == 0.6 && !r.isGuiding)
        #expect(r.fire(at: 0.6) == [] && r.isGuiding && r.deadline == nil)
        #expect(r.up(at: 2) == [] && r.isIdle && !r.isGuiding)
        // The next press is an ordinary one again.
        _ = r.down(at: 3)
        #expect(r.up(at: 3.1) == [.trigger(.click)])
    }
    @Test func aQuickClickNeverShowsIt() {
        var r = recognizer(usual)
        _ = r.down(at: 0)
        #expect(r.up(at: 0.3) == [.trigger(.click)] && !r.isGuiding)
    }
    @Test func draggingFromItStillWorks() {
        var r = recognizer(usual)
        _ = r.down(at: 0); _ = r.fire(at: 0.6)
        #expect(r.leaning == nil)
        #expect(r.moved(dx: -15, dy: 3) == [] && r.leaning == .dragLeft && r.isGuiding)
        #expect(r.moved(dx: -30, dy: 0) == [.trigger(.dragLeft)] && !r.isGuiding && r.leaning == nil)
    }
    @Test func turningTheWheelEndsIt() {
        var r = recognizer([.scrollUp: .system(.volumeUp)])
        _ = r.down(at: 0); _ = r.fire(at: 0.6)
        #expect(r.scrolled(1, at: 1) == [.trigger(.scrollUp)] && !r.isGuiding)
    }
    @Test func aHoldActionGoesFirst() {
        var r = recognizer(usual.merging([.hold: .system(.mute)]) { $1 })
        _ = r.down(at: 0)
        #expect(r.fire(at: 0.35) == [.trigger(.hold)] && !r.isGuiding)
    }
    @Test func nothingToShowMeansNoGuide() {
        for actions in [[.click: .system(.back)], [.click: .system(.back), .dragLeft: .disabled]] as [[Trigger: Action]] {
            var r = recognizer(actions)
            _ = r.down(at: 0)
            #expect(r.deadline == nil)
        }
        var off = recognizer(usual, guide: nil)
        _ = off.down(at: 0)
        #expect(off.deadline == nil)
    }
    @Test func settingIsOnUnlessTurnedOff() throws {
        var c = AppConfig()
        #expect(c.showsGestures && c.resolved(for: nil).timing.guide == 0.6)
        c.showsGestures = false
        let back = try JSONDecoder().decode(AppConfig.self, from: JSONEncoder().encode(c))
        #expect(!back.showsGestures && back.resolved(for: nil).timing.guide == nil)
        #expect(c.differences(from: AppConfig()) == [.gestures])
    }
}

@Suite struct FeelFinderTests {
    private func run(_ answers: [FeelFinder.Answer], swaps: [Bool] = [], from s: ScrollSettings = ScrollSettings()) -> ScrollSettings {
        var f = FeelFinder(from: s, swaps: swaps)
        for a in answers { f.answer(a) }
        #expect(f.isDone)
        return f.settings
    }
    @Test func followsTheAnswers() {
        let low = run([.first, .first, .first, .first, .first]), high = run(Array(repeating: .second, count: 5))
        #expect(low.smoothness < 0.2 && low.speed < 0.7 && !low.adaptive)
        #expect(high.smoothness > 0.8 && high.speed > 1.5 && high.adaptive)
        let same = run(Array(repeating: .same, count: 5))
        #expect(same.smoothness == 0.5 && same.speed == 1 && same.adaptive)
    }
    @Test func swappingSidesDoesNotChangeTheResult() {
        #expect(run([.first, .second, .first, .second, .first]) == run([.second, .first, .second, .first, .second], swaps: Array(repeating: true, count: 5)))
    }
    @Test func samplesDifferInOneQualityOnly() {
        var f = FeelFinder(from: ScrollSettings())
        while let q = f.quality {
            let (a, b) = f.samples
            #expect((a.smoothness != b.smoothness) == (q == .glide))
            #expect((a.speed != b.speed) == (q == .speed))
            #expect((a.adaptive != b.adaptive) == (q == .adaptive))
            f.answer(.second)
        }
        f.answer(.first)
        #expect(f.round == FeelFinder.rounds)
    }
    @Test func keepsTheOtherChoices() {
        var s = ScrollSettings(); s.reverse = true; s.edgeBounce = false; s.smooth = false; s.hasOwnSideways = true
        let r = run(Array(repeating: .first, count: 5), from: s)
        #expect(r.reverse && !r.edgeBounce && r.smooth && r.sideways == s.sideways)
    }
}
