import Foundation
import Testing
@testable import ScurryCore

/// The checks can't change a value while they look at it, so these hold one.
private final class Judge { var j = TapJudge(); func down(at t: Double) { j.down(at: t) }; func used() { j.used() }; func forget() { j.forget() }; func up(at t: Double) -> Bool { j.up(at: t) } }
private final class Steps { var s = SlideSteps(); func move(_ mm: Double, step: Double) -> Int { s.move(mm, step: step) } }
private final class Pad {
    var r: PadRecognizer
    init(_ s: TrackpadSettings) { r = PadRecognizer(settings: s, width: 130, height: 80) }
    var isSliding: Bool { r.isSliding }
    func frame(_ t: [PadTouch], _ n: PadRecognizer.Now) -> [PadRecognizer.Output] { r.frame(t, n) }
    func cancel() -> [PadRecognizer.Output] { r.cancel() }
}

@Suite struct ScheduleDateTests {
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Kolkata")!; return c }
    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }

    @Test func oneStartHasOneNameThroughMidnight() {
        let night = DisplayMoment(.time, 22 * 60 + 30, preset: "night"), sun = Sun.typical
        for (y, m, d, y2, m2, d2) in [(2027, 1, 31, 2027, 2, 1), (2026, 12, 31, 2027, 1, 1), (2027, 2, 28, 2027, 3, 1), (2028, 2, 28, 2028, 2, 29), (2027, 6, 10, 2027, 6, 11)] {
            let evening = night.mark(at: date(y, m, d, 23), sun: sun, calendar: calendar), after = night.mark(at: date(y2, m2, d2, 1), sun: sun, calendar: calendar)
            #expect(evening == after); #expect(evening.hasSuffix("\(y)-\(m)-\(d)"))
            #expect(night.mark(at: date(y2, m2, d2, 22, 30), sun: sun, calendar: calendar) != evening)
        }
    }
}

@Suite struct KeyTimingTests {
    @Test func aQuickPressAloneIsATap() {
        let j = Judge(); #expect(!j.up(at: 1))
        j.down(at: 1); #expect(j.up(at: 1.15)); #expect(!j.up(at: 1.16))
        j.down(at: 2); #expect(!j.up(at: 2.3))
        j.down(at: 3); j.used(); #expect(!j.up(at: 3.1))
        j.down(at: 4); j.forget(); #expect(!j.up(at: 4.1))
        // Used last time doesn't count this time.
        j.down(at: 5); #expect(j.up(at: 5.1))
    }
    @Test func snippetsFillIn() {
        func fill(_ t: String, _ clip: String = "") -> (String, Int) { let f = Snippet(name: "", text: t).filled(date: "2 Jan", time: "9:41", clipboard: clip); return (f.text, f.back) }
        #expect(fill("Hi {cursor}, on {date} at {time}") == ("Hi , on 2 Jan at 9:41", 19 - 1))
        #expect(fill("{clipboard}!", "{date}{cursor}") == ("{date}{cursor}!", 0))
        #expect(fill("{ } {what} {") == ("{ } {what} {", 0)); #expect(fill("a{cursor}b{cursor}c") == ("abc", 2)); #expect(fill("{cursor}👍🏽é") == ("👍🏽é", 2))
        #expect(fill("{clipboard}", String(repeating: "x", count: 5000)).0.count == Typing.limit)
        #expect(Snippet(name: " ", text: "  Hello there").title == "Hello there"); #expect(!Snippet(name: "", text: "{date}").usesClipboard)
    }
    @Test func twoPresses() throws {
        var c = KeyboardConfig(); let start = KeyCombo(keyCode: 49, modifiers: KeyModifier.control, label: "⌃Space")
        c.starter = start; #expect(c.activeStarter == nil)
        c.sequences = [KeyShortcut(KeyCombo(keyCode: 1, modifiers: 0, label: "S"), .system(.copy)), KeyShortcut(KeyCombo(keyCode: 53, modifiers: 0, label: "Escape"), .system(.paste))]
        #expect(c.activeStarter == start); #expect(c.sequenceKeys.map(\.combo.keyCode) == [1])
        #expect(c.conflict(KeyShortcut(start, .system(.copy))) == .taken)
        c.starter = KeyCombo(keyCode: 1, modifiers: 0, label: "S"); #expect(c.activeStarter == nil); #expect(c.sanitized().starter == nil)
        var s = KeyShortcut(KeyCombo(keyCode: 8, modifiers: KeyModifier.command, label: "⌘C"), .system(.mute)); s.held = .system(.copy)
        #expect(c.conflict(s) == .pressesItself); c.shortcuts = [s]; #expect(c.sanitized().shortcuts[0].held == nil)
        // Settings from before any of this still load.
        let old = try JSONDecoder().decode(KeyboardConfig.self, from: Data(#"{"isOn":true,"layer":[]}"#.utf8)); #expect(old == KeyboardConfig())
        var a = AppConfig(); a.keyboard = c; a.keyboard.tapped = .shortcut(name: "Tap"); #expect(a.everyAction.contains(.system(.copy)) && a.everyAction.contains(.shortcut(name: "Tap")))
    }
}

@Suite struct LinkTests {
    private func link(_ s: String) -> LinkCommand? { URL(string: s).flatMap(LinkCommand.init) }
    @Test func understandsWhatItShould() {
        #expect(link("scurry://brightness?level=50") == .level(.brightness, .to(0.5), display: nil))
        #expect(link("scurry:brightness?level=50%25&display=LG%20FHD") == .level(.brightness, .to(0.5), display: "LG FHD"))
        #expect(link("SCURRY://Volume?level=-10") == .level(.volume, .by(-0.1), display: nil)); #expect(link("scurry://contrast?level=+5") == .level(.contrast, .by(0.05), display: nil))
        #expect(link("scurry://preset?name=Evening") == .preset("Evening")); #expect(link("scurry://input?to=HDMI%201&display=LG") == .input(.hdmi1, display: "LG"))
        #expect(link("scurry://follow?on=1") == .follow(true)); #expect(link("scurry://pause") == .pause(nil)); #expect(link("scurry://pause?on=off") == .pause(false)); #expect(link("scurry://rescue") == .rescue)
    }
    @Test func refusesEverythingElse() {
        for bad in ["https://brightness?level=50", "scurry://", "scurry://brightness", "scurry://brightness?level=abc", "scurry://brightness?level=nan", "scurry://brightness?level=500", "scurry://brightness?level=1e9",
                    "scurry://openapp?path=/bin/sh", "scurry://type?text=hi", "scurry://input?to=9", "scurry://preset?name=", "scurry://pause?on=maybe", "scurry://run?name=x", "scurry://preset?name=" + String(repeating: "a", count: 600)] { #expect(link(bad) == nil, "\(bad)") }
    }
    @Test func findsTheDisplay() {
        let names = ["Built-in display", "LG FHD", "LG UltraFine"]
        #expect(LinkCommand.match("lg fhd", in: names) == 1); #expect(LinkCommand.match("fine", in: names) == 2); #expect(LinkCommand.match("LG", in: names) == nil); #expect(LinkCommand.match("Dell", in: names) == nil)
    }
}

@Suite struct PackTests {
    private static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Packs")
    private func packs() throws -> [AppPack] { try FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }.map { try #require(AppPack.read(Data(contentsOf: $0)), "\($0.lastPathComponent)") } }

    @Test func everyPackIsGood() throws {
        let all = try packs(); #expect(all.count == 5); #expect(Set(all.map(\.id)).count == 5)
        for p in all { #expect((8...16).contains(p.items.count)); for i in p.items { #expect(!i.name.isEmpty); if case .key(let k) = i.action { #expect(!k.label.contains("Key "), "\(k.label)") } } }
        #expect(AppPack.read(Data(#"{"id":"a","name":"a","bundleIDs":["b"],"summary":"","items":[{"button":0,"trigger":"click","name":"x","system":"copy"}]}"#.utf8)) == nil)
    }
    @Test func addingAndRemovingLeavesNoTrace() throws {
        let pack = try #require(try packs().first { $0.id == "vscode" }), app = pack.bundleIDs[0]
        var c = AppConfig(); let before = c
        c.add(pack, app: app, name: pack.name); #expect(c.appProfiles.count == 1); #expect(c.appProfiles[0].mappings.count == pack.items.count)
        #expect(c.conflicts(pack, app: app).isEmpty)
        c = try JSONDecoder().decode(AppConfig.self, from: JSONEncoder().encode(c))
        c.remove(pack: pack.id); #expect(c == before)
    }
    @Test func ownSettingsComeBack() throws {
        let pack = try #require(try packs().first { $0.id == "figma" }), app = pack.bundleIDs[0]
        var c = AppConfig(); var p = Profile(name: "Figma", bundleID: app); p.set([.click: .system(.copy), .hold: .system(.paste)], button: 3); p.set([.click: .passThrough], button: 4); c.appProfiles = [p]
        #expect(Set(c.conflicts(pack, app: app).map(\.button)) == [3, 4])
        var kept = c; kept.add(pack, app: app, name: "", keeping: ["3 click"]); #expect(kept.appProfiles[0].actions(for: 3)[.click] == .system(.copy))
        c.add(pack, app: app, name: ""); #expect(c.appProfiles[0].actions(for: 3)[.click] != .system(.copy)); #expect(c.appProfiles[0].actions(for: 3)[.hold] == .system(.paste))
        // Changed by hand since, so it stays.
        c.appProfiles[0].set([.dragLeft: .system(.mute)], button: 3)
        c.remove(pack: "figma"); #expect(c.appProfiles[0].actions(for: 3) == [.click: .system(.copy), .hold: .system(.paste), .dragLeft: .system(.mute)]); #expect(c.appProfiles[0].usesNormally(4))
    }
}

@Suite struct SharpAndLightTests {
    @Test func sizesKeepTheShape() {
        let four = SharpSize.choices(pixelWidth: 3840, pixelHeight: 2160); #expect(four.contains(SharpSize(width: 2560, height: 1440))); #expect(four.contains(SharpSize(width: 1920, height: 1080)))
        let qhd = SharpSize.choices(pixelWidth: 2560, pixelHeight: 1440); #expect(qhd.first == SharpSize(width: 2560, height: 1440)); #expect(qhd.contains(SharpSize(width: 1920, height: 1080)))
        for s in four + qhd + SharpSize.choices(pixelWidth: 3440, pixelHeight: 1440) { #expect(s.width % 2 == 0 && s.height % 2 == 0 && s.isSensible && s.width * 2 <= 7680) }
        #expect(SharpSize.choices(pixelWidth: 1280, pixelHeight: 1024).isEmpty)
    }
    @Test func safetyComesBeforeLight() {
        func light(_ w: Double? = 1.5, headroom: Double = 8, heat: Int = 0, battery: Double? = 0.5, plugged: Bool = false) -> Double? { ExtraLight.allowed(wanted: w, headroom: headroom, heat: heat, battery: battery, isPluggedIn: plugged) }
        #expect(light() == 1.5); #expect(light(9) == ExtraLight.most); #expect(light(nil) == nil); #expect(light(headroom: 2) == nil); #expect(light(heat: 2) == nil); #expect(light(battery: 0.1) == nil); #expect(light(battery: 0.1, plugged: true) == 1.5)
        var d = DisplaySettings(); d.extraBrightness = 7; #expect(d.extraBrightness == ExtraLight.most); d.extraBrightness = .nan; #expect(d.extraBrightness == nil)
    }
    @Test func oneDisplayAlwaysStaysOn() { #expect(!DisplaysOff.canTurnOff(1, on: [1])); #expect(DisplaysOff.canTurnOff(1, on: [1, 2])); #expect(!DisplaysOff.canTurnOff(3, on: [1, 2])) }
}

@Suite struct PadTests {
    private func pad(_ change: (inout TrackpadSettings) -> Void = { _ in }) -> Pad { var s = TrackpadSettings(); s.slides = true; change(&s); return Pad(s) }
    /// Moves one finger in small steps and lifts it.
    private func slide(_ p: Pad, from a: (Double, Double), to b: (Double, Double), at start: Double = 0, length: Double = 8, keys: ModifierSet = [], typed: Double = .infinity) -> [PadRecognizer.Output] {
        var out: [PadRecognizer.Output] = []
        for i in 0...20 { let f = Double(i) / 20; out += p.frame([PadTouch(id: 1, x: a.0 + (b.0 - a.0) * f, y: a.1 + (b.1 - a.1) * f, length: length)], .init(time: start + Double(i) * 0.01, keys: keys, sinceTyping: typed)) }
        return out + p.frame([], .init(time: start + 0.22))
    }
    private func total(_ o: [PadRecognizer.Output]) -> Double { o.reduce(0) { if case .slid(_, let d) = $1 { $0 + d } else { $0 } } }

    @Test func aSlideAlongAnEdge() {
        let p = pad(); let up = slide(p, from: (3, 20), to: (4, 60))
        #expect(up.first == .slideBegan(.left)); #expect(up.last == .slideEnded(.left)); #expect((34...38).contains(total(up)))
        #expect(total(slide(p, from: (128, 60), to: (126, 20))) < -34)
        #expect(slide(p, from: (60, 20), to: (60, 60)).isEmpty); #expect(slide(p, from: (3, 40), to: (60, 42)).isEmpty)
        // Off until chosen.
        #expect(slide(p, from: (40, 2), to: (90, 2)).isEmpty); let b = pad { $0.bottom = .scrub }; #expect(slide(b, from: (40, 2), to: (90, 2)).first == .slideBegan(.bottom))
    }
    @Test func accidentsDontCount() {
        let p = pad(); #expect(slide(p, from: (3, 20), to: (4, 60), length: 25).isEmpty); #expect(slide(p, from: (3, 20), to: (4, 60), typed: 0.1).isEmpty)
        let k = pad { $0.requiredKey = .option }; #expect(slide(k, from: (3, 20), to: (4, 60)).isEmpty); #expect(!slide(k, from: (3, 20), to: (4, 60), keys: .option).isEmpty)
        let l = pad { $0.lowerPartOnly = true }; #expect(slide(l, from: (3, 70), to: (4, 20)).isEmpty); #expect(!slide(l, from: (3, 20), to: (4, 70)).isEmpty)
        // Coming in from the middle isn't a slide.
        #expect(slide(p, from: (30, 40), to: (2, 41)).isEmpty)
    }
    @Test func aSecondFingerEndsASlide() {
        let p = pad(); var out: [PadRecognizer.Output] = []
        for i in 0...10 { out += p.frame([PadTouch(id: 1, x: 3, y: 20 + Double(i))], .init(time: Double(i) / 100)) }
        #expect(p.isSliding)
        out = p.frame([PadTouch(id: 1, x: 3, y: 30), PadTouch(id: 2, x: 60, y: 30)], .init(time: 0.12)); #expect(out == [.slideEnded(.left)])
        #expect(p.frame([PadTouch(id: 1, x: 3, y: 50)], .init(time: 0.13)).isEmpty); #expect(p.frame([], .init(time: 0.2)).isEmpty)
        #expect(!slide(p, from: (3, 20), to: (4, 60), at: 1).isEmpty)
        for i in 0...10 { _ = p.frame([PadTouch(id: 1, x: 3, y: 20 + Double(i))], .init(time: 2 + Double(i) / 100)) }
        #expect(p.cancel() == [.slideEnded(.left)]); #expect(!p.isSliding)
    }
    @Test func cornersTapAndHold() {
        let p = pad { $0[.topRight].doubleTap = .system(.copy); $0[.topRight].hold = .system(.paste) }
        func tap(_ t: Double, _ x: Double = 125) -> [PadRecognizer.Output] { p.frame([PadTouch(id: 1, x: x, y: 76)], .init(time: t)) + p.frame([], .init(time: t + 0.08)) }
        #expect(tap(0).isEmpty); #expect(tap(0.2) == [.doubleTapped(.topRight)]); #expect(tap(0.4).isEmpty); #expect(tap(2).isEmpty); #expect(tap(3).isEmpty)
        var out: [PadRecognizer.Output] = []; for i in 0...70 { out += p.frame([PadTouch(id: 1, x: 125, y: 76)], .init(time: 5 + Double(i) / 100)) }
        #expect(out == [.held(.topRight)]); #expect(p.frame([], .init(time: 6)).isEmpty)
        #expect(tap(8, 4).isEmpty && tap(8.2, 4).isEmpty)
    }
    @Test func threeFingersAndSwipes() {
        let p = pad { $0.threeFingerTap = .system(.middleClick) }; let three = (1...3).map { PadTouch(id: $0, x: 30 * Double($0), y: 40) }
        _ = p.frame([three[0]], .init(time: 0)); _ = p.frame(three, .init(time: 0.02)); _ = p.frame([three[1]], .init(time: 0.1)); #expect(p.frame([], .init(time: 0.12)) == [.threeFingerTap])
        _ = p.frame(three, .init(time: 1)); #expect(p.frame([], .init(time: 1.6)).isEmpty)
        let four = three + [PadTouch(id: 4, x: 110, y: 40)]; _ = p.frame(four, .init(time: 2)); #expect(p.frame([], .init(time: 2.1)).isEmpty)
        var out: [PadRecognizer.Output] = []; for i in 0...20 { out += p.frame([1, 2].map { PadTouch(id: $0, x: 80 - Double(i), y: 30 + 15 * Double($0)) }, .init(time: 3 + Double(i) / 100)) }
        #expect(out == [.swiped(.dragLeft)])
    }
    @Test func stepsAddUp() {
        var s = Steps(); #expect((0..<10).reduce(0) { a, _ in a + s.move(0.75, step: 2.5) } == 3); s = Steps(); _ = s.move(2.4, step: 2.5); #expect(s.move(-2.5, step: 2.5) == -1); #expect(s.move(.nan, step: 1) == 0)
        #expect(abs(SlideSteps.levelStep(percent: 2, edge: 100, sensitivity: 1, isFine: false) - 1.4) < 1e-9); #expect(SlideSteps.levelStep(percent: 5, edge: 100, sensitivity: 1, isFine: true) < SlideSteps.levelStep(percent: 5, edge: 100, sensitivity: 1, isFine: false))
    }
    @Test func nothingIsReadUntilAsked() throws {
        var t = TrackpadSettings(); #expect(!t.isNeeded); t.slides = true; #expect(t.isNeeded); t.left = .off; t.right = .off; #expect(!t.isNeeded); t[.topLeft].hold = .system(.copy); #expect(t.isNeeded); t[.topLeft].hold = nil; #expect(t.corners.isEmpty)
        #expect(try JSONDecoder().decode(TrackpadSettings.self, from: Data("{}".utf8)) == TrackpadSettings())
        var c = AppConfig(); c.trackpad.threeFingerTap = .openFile(path: "/x"); #expect(c.everyAction.contains(.openFile(path: "/x"))); #expect(c.differences(from: AppConfig()) == [.trackpad])
        c.trackpad.edgeWidth = .infinity; #expect(c.sanitized().trackpad.edgeWidth == 9)
    }
}

@Suite struct LogitechTests {
    @Test func messagesAreWellFormed() {
        #expect(HIDPP.find(.controls, device: 0xFF).prefix(6) == [0x11, 0xFF, 0, 0x0A, 0x1B, 0x04]); #expect(HIDPP.find(.dpi, device: 1).count == 20)
        #expect(HIDPP.divert(0x00C3, true, moves: true, feature: 9, device: 0xFF).prefix(7) == [0x11, 0xFF, 9, 0x3A, 0, 0xC3, 0x33]); #expect(HIDPP.divert(0x00C3, false, moves: true, feature: 9, device: 0xFF)[6] == 0x22)
        #expect(HIDPP.setDPI(1600, feature: 4, device: 2).prefix(7) == [0x11, 2, 4, 0x3A, 0, 0x06, 0x40]); #expect(HIDPP.divertThumb(true, feature: 5, device: 1).prefix(6) == [0x11, 1, 5, 0x2A, 1, 0])
    }
    @Test func repliesAreRead() {
        let ask = HIDPP.find(.dpi, device: 0xFF); let ok = HIDPP.Reply([0x11, 0xFF, 0, 0x0A, 7, 0, 0] + [UInt8](repeating: 0, count: 13))
        #expect(ok?.answers(ask) == true); #expect(ok?.values.first == 7); #expect(ok?.isError == false)
        let no = HIDPP.Reply([0x10, 1, 0x8F, 0, 0x1A, 9, 0]); #expect(no?.isError == true); #expect(no?.answers(HIDPP.ping(device: 1)) == true)
        #expect(HIDPP.Reply([0x02, 1, 2, 3, 4, 5, 6]) == nil); #expect(HIDPP.Reply([]) == nil); #expect(HIDPP.Reply([0x11, 0xFF, 9, 0x00, 0, 0xC3, 0])?.isMine == false)
        #expect(HIDPP.pressed([0, 0xC3, 0, 0, 0, 0, 0, 0, 0]) == [0xC3]); #expect(HIDPP.pressed([0, 0, 0, 0, 0, 0, 0, 0]).isEmpty); #expect(HIDPP.movement([0xFF, 0xFE, 0, 3])! == (-2, 3)); #expect(HIDPP.turn([0xFF, 0xFF]) == -1); #expect(HIDPP.movement([1]) == nil)
    }
    @Test func speedsAreListed() {
        #expect(HIDPP.speeds([0, 0x00, 0xC8, 0xE0, 0x32, 0x01, 0x90, 0, 0]) == [200, 250, 300, 350, 400]); #expect(HIDPP.speeds([0, 0x03, 0x20, 0x06, 0x40, 0, 0]) == [800, 1600]); #expect(HIDPP.speeds([0]).isEmpty); #expect(HIDPP.speeds([0, 0, 1, 0xE0, 1, 0xDF, 0xFF, 0, 0]).count == 2000)
        var l = LogitechSettings(); l.dpi = 999_999; l.thumb = "nonsense"; #expect(l.sanitized() == LogitechSettings())
    }
}
