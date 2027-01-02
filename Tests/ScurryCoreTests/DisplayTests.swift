import Foundation
import Testing
@testable import ScurryCore

@Suite struct DisplayTests {
    let lg = MonitorID(vendor: 0x1E6D, model: 0x335C, serial: 7), other = MonitorID(vendor: 0x10AC, model: 1, serial: 2)

    @Test func stepsLandOnWholePercents() throws {
        #expect(LevelStep.next(0.43, up: true, percent: 5) == 0.45)
        #expect(LevelStep.next(0.43, up: false, percent: 5) == 0.4)
        #expect(LevelStep.next(0.995, up: true, percent: 10) == 1)
        #expect(LevelStep.next(0.01, up: false, percent: 2) == 0)
        #expect(LevelStep.next(.nan, up: true, percent: 1) == 0.01)
        for p in LevelStep.choices {
            var v = 0.0, n = 0
            while v < 1, n < 200 { v = LevelStep.next(v, up: true, percent: p); n += 1 }
            #expect(n == 100 / p)
            while v > 0, n < 400 { v = LevelStep.next(v, up: false, percent: p); n += 1 }
            #expect(n == 200 / p)
        }
        // Settings saved before there was a choice still open.
        let old = try JSONEncoder().encode(DisplaySettings())
        #expect(!String(decoding: old, as: UTF8.self).contains("step"))
        var s = try JSONDecoder().decode(DisplaySettings.self, from: old); #expect(s.stepPercent == 2)
        s.stepPercent = 1; #expect(try JSONDecoder().decode(DisplaySettings.self, from: JSONEncoder().encode(s)).stepPercent == 1)
    }

    @Test func finishingKeepsWhatWasWaiting() {
        var q = ChangeQueue(); q.put(.brightness, 40); q.put(.contrast, 10)
        let all = q.finish(with: [(.contrast, 70), (.red, 50)])
        #expect(all.map(\.0) == [.brightness, .contrast, .red])
        #expect(all.map(\.1) == [40, 70, 50])
        #expect(q.isEmpty)
    }

    @Test func colourProfilesBelongToThisMac() {
        var old = DisplaySettings(), mine = MonitorSettings(id: lg, name: "LG")
        mine.profile = "/a.icc"; mine.ownProfile = "/own.icc"; old[lg] = mine
        // Another copy of the settings says something else.
        var new = DisplaySettings(), theirs = MonitorSettings(id: lg, name: "LG"), far = MonitorSettings(id: other, name: "Far")
        theirs.profile = "/b.icc"; far.profile = "/c.icc"; new[lg] = theirs; new[other] = far
        new.keepOriginals(from: old)
        #expect(new[lg]?.profile == "/a.icc")
        #expect(new[lg]?.ownProfile == "/own.icc")
        #expect(new[other]?.profile == nil)
        // A reset still knows what to go back to.
        var fresh = DisplaySettings(); fresh.keepOriginals(from: old)
        #expect(fresh[lg]?.ownProfile == "/own.icc")
    }

    // The requests and the reply are what a real LG monitor accepted and sent.
    @Test func messages() {
        let ask: [UInt8] = [0x82, 0x01, 0x10, 0xAC], change: [UInt8] = [0x84, 0x03, 0x10, 0x01, 0x2C, 0x85]
        #expect(DDC.get(.brightness) == ask)
        #expect(DDC.set(.brightness, to: 300) == change)
        let reply: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x28, 0xE8]
        #expect(DDC.read(reply, .brightness) == DDC.Value(now: 40, max: 100))
        #expect(DDC.read(reply, .contrast) == nil)
        #expect(DDC.read([0x6E, 0x80, 0xBE, 0x6E, 0x80, 0xBE, 0x6E, 0x80, 0xBE, 0x6E, 0x80], .brightness) == nil)
        for i in reply.indices where i != 0 { var bad = reply; bad[i] ^= 1; #expect(DDC.read(bad, .brightness) == nil) }
        #expect(DDC.read([], .brightness) == nil)
    }
    @Test func unsupportedAndOddReplies() {
        func reply(_ c: UInt8, _ result: UInt8, max: UInt16, now: UInt16) -> [UInt8] {
            let b: [UInt8] = [0x6E, 0x88, 0x02, result, c, 0, UInt8(max >> 8), UInt8(max & 255), UInt8(now >> 8), UInt8(now & 255)]
            return b + [b.reduce(0x50, ^)]
        }
        #expect(DDC.read(reply(0x12, 1, max: 100, now: 50), .contrast) == nil)
        #expect(DDC.read(reply(0x12, 0, max: 0, now: 0), .contrast) == nil)
        #expect(DDC.read(reply(0x62, 0, max: 255, now: 100), .volume) == DDC.Value(now: 100, max: 100))
        #expect(DDC.read(reply(0x60, 0, max: 3, now: 17), .input)?.now == 17)
        let v = DDC.Value(now: 20, max: 80)
        #expect(v.level == 0.25 && v.raw(0.5) == 40 && v.raw(7) == 80 && v.raw(-1) == 0 && v.raw(.nan) == 0)
    }
    @Test func changesNeverFlood() {
        var q = ChangeQueue(), sent: [(Double, Int)] = []
        for ms in 0..<1000 { let t = Double(ms) / 1000; q.put(.brightness, ms); if let c = q.take(at: t) { sent.append((t, c.value)) } }
        #expect(sent.count <= 10 && sent.count >= 9)
        #expect(zip(sent, sent.dropFirst()).allSatisfy { $1.0 - $0.0 >= ChangeQueue.spacing - 1e-9 })
        // The newest value always gets there in the end.
        #expect(q.take(at: 5)?.value == 999 && q.isEmpty && q.take(at: 9) == nil)
        q.put(.contrast, 1); q.put(.red, 2); q.put(.contrast, 3)
        #expect(q.take(at: 20)?.value == 3); #expect(q.take(at: 20) == nil); #expect(q.take(at: 21)?.control == .red)
    }
    @Test func edid() {
        var b = [UInt8](repeating: 0, count: 128)
        b.replaceSubrange(0..<16, with: [0, 255, 255, 255, 255, 255, 255, 0, 0x1E, 0x6D, 0x5C, 0x33, 7, 0, 0, 0])
        b.replaceSubrange(54..<72, with: [0, 0, 0, 0xFC, 0] + Array("LG FHD\n      ".utf8))
        #expect(EDID(b) == nil)
        b[127] = 0 &- b[0..<127].reduce(0, &+)
        #expect(EDID(b)?.id == lg && EDID(b)?.name == "LG FHD" && EDID(Array(b.prefix(20))) == nil)
    }
    @Test func cablesFindTheirDisplays() {
        let twin = MonitorID(vendor: lg.vendor, model: lg.model, serial: 9)
        #expect(EDID.match([lg, other], cables: [other, lg]) == [1, 0])
        #expect(EDID.match([twin, lg], cables: [lg, twin]) == [1, 0])
        #expect(EDID.match([lg, lg], cables: [lg, lg]) == [0, 1])
        #expect(EDID.match([lg], cables: [nil]) == [0])
        #expect(EDID.match([lg, other], cables: [nil]) == [nil, nil])
        #expect(EDID.match([lg], cables: [other]) == [nil])
        #expect(EDID.match([], cables: [lg]) == [])
    }
    @Test func brightnessMatching() {
        var m = BrightnessMatch([.init(mac: 0.2, monitor: 0.1), .init(mac: 0.5, monitor: 0.4), .init(mac: 0.8, monitor: 0.9)])
        #expect(m.level(0.2) == 0.1 && m.level(0) == 0.1 && m.level(1) == 0.9 && abs(m.level(0.35) - 0.25) < 1e-9 && m.level(.nan) == 0.1)
        m.set(.init(mac: 0.55, monitor: 0.95))
        #expect(m.pairs.count == 3 && abs(m.level(0.55) - 0.95) < 1e-9 && abs(m.level(0.8) - 0.95) < 1e-9)
        var random = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            m.set(.init(mac: .random(in: -0.2...1.2, using: &random), monitor: .random(in: -0.2...1.2, using: &random)))
            #expect(zip(m.pairs, m.pairs.dropFirst()).allSatisfy { $1.mac - $0.mac >= BrightnessMatch.apart - 1e-6 && $1.monitor >= $0.monitor })
            #expect(m.pairs.allSatisfy { (0...1).contains($0.monitor) && (0...1).contains($0.mac) })
        }
        #expect(BrightnessMatch([]).pairs.count == 1)
        #expect(BrightnessMatch([.init(mac: .nan, monitor: 1)]).pairs.count == 1)
    }
    @Test func glides() {
        #expect(LevelGlide.steps(from: 0.5, to: 0.51) == [0.51])
        let s = LevelGlide.steps(from: 0.8, to: 0.3)
        #expect(s.count == 5 && s.last == 0.3 && s == s.sorted(by: >))
    }
    @Test func whiteOnlyGoesDown() {
        var c = WhiteTint.Colours(red: 50, green: 50, blue: 50)
        #expect(WhiteTint.blue.corrected(c, most: 100) == .init(red: 50, green: 50, blue: 48))
        #expect(WhiteTint.yellow.corrected(c, most: 100) == .init(red: 48, green: 48, blue: 50))
        #expect(WhiteTint.pink.corrected(c, most: 100) == .init(red: 48, green: 50, blue: 48))
        for _ in 0..<100 { c = WhiteTint.green.corrected(c, most: 100) }
        #expect(c == .init(red: 50, green: 25, blue: 50))
        #expect(WhiteTint.green.corrected(.init(red: 9, green: 9, blue: 9), most: 100).green == 9)
    }
    @Test func sunOverChennai() {
        // Published times for 2 January: about 6:31 and 17:54.
        let s = Sun(latitude: 13.08, longitude: 80.27, day: 2, offsetMinutes: 330)!
        #expect(abs(s.rise - (6 * 60 + 31)) <= 4 && abs(s.set - (17 * 60 + 54)) <= 4)
        #expect(Sun(latitude: 80, longitude: 0, day: 2, offsetMinutes: 0) == nil)
        let table = "# comment\nIN\t+2232+08822\tAsia/Kolkata\nUS\t+404251-0740023\tAmerica/New_York\tEastern\n"
        let k = Sun.place(of: "Asia/Kolkata", in: table)!, ny = Sun.place(of: "America/New_York", in: table)!
        #expect(abs(k.latitude - 22.533) < 0.01 && abs(k.longitude - 88.367) < 0.01 && abs(ny.latitude - 40.7) < 0.01 && abs(ny.longitude + 74) < 0.01)
        #expect(Sun.place(of: "Nowhere", in: table) == nil)
    }
    @Test func schedule() {
        let all = DisplayMoment.usual, sun = Sun(rise: 390, set: 1080)
        func at(_ m: Int) -> String? { DisplayMoment.current(all, at: m, sun: sun)?.preset }
        #expect(at(389) == "night" && at(390) == "day" && at(1079) == "day" && at(1080) == "evening" && at(1350) == "night" && at(0) == "night")
        #expect(DisplayMoment.current([], at: 5, sun: sun) == nil)
        #expect(DisplayMoment(.sunrise, -400, preset: "day").time(sun) == 1430)
    }
    @Test func targets() {
        var t = DisplayTargets()
        #expect(t.screens(at: .zero).isEmpty)
        t.spots = [.init(id: other, frame: CGRect(x: 0, y: 0, width: 100, height: 100), isBuiltIn: true, isChosen: false),
                   .init(id: lg, frame: CGRect(x: 100, y: 0, width: 100, height: 100), isBuiltIn: false, isChosen: true)]
        #expect(t.screens(at: CGPoint(x: 50, y: 50)).isEmpty && t.screens(at: CGPoint(x: 150, y: 50)) == [lg])
        t.target = .all; #expect(t.screens(at: .zero) == [other, lg])
        t.target = .chosen; #expect(t.screens(at: .zero) == [lg])
        // Mirrored: both cover the same place.
        t.target = .pointer; t.spots[1].frame = t.spots[0].frame
        #expect(t.screens(at: CGPoint(x: 50, y: 50)) == [lg])
        t.target = .all; t.spots.removeLast(); #expect(t.screens(at: .zero).isEmpty)
    }
    @Test func limitsAndInputs() {
        var m = MonitorSettings(id: lg, name: "LG")
        m.lowest = 0.3; m.highest = 0.2
        #expect(m.highest >= m.lowest + 0.099 && m.within(0) == m.lowest && m.within(1) == m.highest)
        #expect(m.input(now: 17) == .hdmi1 && m.input(after: 17) == .hdmi2 && m.input(after: 27) == .displayPort1)
        m.setCode(144, for: .hdmi1); #expect(m.code(.hdmi1) == 144 && m.input(now: 144) == .hdmi1)
        m.setCode(900, for: .hdmi1); #expect(m.code(.hdmi1) == 17)
        for i in DisplayInput.allCases where i != .hdmi1 { m.setInput(i, used: false) }
        #expect(m.inputs == [.hdmi1] && m.input(after: 17) == nil)
    }
    @Test func neverFullyDark() {
        #expect(Dimming.cover(brightness: 0) == 0.9 && Dimming.cover(brightness: 1) == 0 && Dimming.cover(brightness: -5) == 0.9 && Dimming.cover(brightness: .nan) == 0)
    }
    @Test func savedAndCleaned() throws {
        var c = AppConfig()
        #expect(try JSONDecoder().decode(AppConfig.self, from: JSONEncoder().encode(c)).displays == DisplaySettings())
        var m = MonitorSettings(id: lg, name: "LG"); m.levels = DisplayLevels(brightness: 7, contrast: -1, dimming: 1); m.original = [16: 40]; m.match = .guess
        c.displays[lg] = m; c.displays.presets[0].brightness = 9; c.displays.automatic = .follow
        c.appProfiles = [Profile(name: "Photos", bundleID: "com.apple.Photos")]; c.appProfiles[0].brightness = 3
        let back = try SettingsFile.read(JSONEncoder().encode(c))
        #expect(back.displays[lg]?.levels == DisplayLevels(brightness: 1, contrast: 0, dimming: 0.9) && back.displays.presets[0].brightness == 1 && back.appProfiles[0].brightness == 1)
        #expect(back.displays.automatic == .follow && back.displays[lg]?.match == .guess)
        #expect(c.differences(from: AppConfig()) == [.apps, .displays])
        var fresh = DisplaySettings(); fresh.keepOriginals(from: back.displays)
        #expect(fresh[lg]?.original == [16: 40] && fresh[lg]?.levels == DisplayLevels())
    }
    @Test func layoutsAndPresets() {
        var d = DisplaySettings()
        d.keep([DisplaySpot(monitor: lg, x: 0, y: 0), DisplaySpot(monitor: other, x: 9, y: 0)])
        d.keep([DisplaySpot(monitor: other, x: 5, y: 0), DisplaySpot(monitor: lg, x: 0, y: 0)])
        #expect(d.layouts.count == 1 && d.layout(for: [lg, other])?.first?.x == 5 && d.layout(for: [lg]) == nil)
        d.keep([DisplaySpot(monitor: lg, x: 0, y: 0), DisplaySpot(monitor: lg, x: 9, y: 0)]); #expect(d.layouts.count == 1)
        #expect(d.preset(after: nil)?.id == "day" && d.preset(after: "day")?.id == "evening" && d.preset(after: "night")?.id == "day")
        var p = d.presets[0]; p.keep(DisplayLevels(brightness: 0.3, contrast: 0.7), for: lg)
        #expect(p.levels(for: lg).contrast == 0.7 && p.levels(for: other) == DisplayLevels(brightness: 0.8))
    }
    @Test func advice() {
        var c = DisplayCheck(); c.width = 1920; c.height = 1080; c.pixelWidth = 1920; c.pixelHeight = 1080; c.nativeWidth = 1920; c.nativeHeight = 1080
        c.hertz = 60; c.mostHertz = 100; c.inches = 24
        #expect(c.advice == [.fasterRate(100)] && c.pixelsPerInch == 92)
        c.hertz = 100; #expect(c.advice.isEmpty)
        c.pixelWidth = 1280; c.pixelHeight = 720; #expect(c.advice == [.belowNative])
        c.isMirrored = true; c.answers = false; #expect(c.advice == [.mirrored, .noAnswer])
    }
    @Test func wheelAndOtherApps() {
        #expect(WheelSet.matching(WheelSet.brightness.actions) == .brightness)
        #expect(Action.system(.contrastUp).repeats(for: .scrollUp) && !Action.system(.blackout).repeats(for: .scrollUp))
        #expect(OtherApps.displayApps(running: ["Finder", "Lunar", nil]) == ["Lunar"])
    }
}
