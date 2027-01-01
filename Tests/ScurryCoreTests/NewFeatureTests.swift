import CoreGraphics
import Foundation
import Testing
@testable import ScurryCore

private func copy<T: Codable>(_ v: T) throws -> T { try JSONDecoder().decode(T.self, from: JSONEncoder().encode(v)) }
private func folder() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("scurry-\(UUID())") }

@Suite struct SidewaysTests {
    @Test func linkedUntilSeparated() throws {
        var s = ScrollSettings(); s.speed = 2; s.reverse = true
        let saved = String(decoding: try JSONEncoder().encode(s), as: UTF8.self)
        #expect(s.going(sideways: true) == s && !saved.contains("sideways"))
        s.hasOwnSideways = true
        // Separating them changes nothing by itself.
        #expect(s.going(sideways: true).speed == 2 && s.going(sideways: true).reverse)
        s.sideways!.reverse = false; s.sideways!.speed = 0.5
        #expect(!s.going(sideways: true).reverse && s.going(sideways: false).reverse && s.going(sideways: false).speed == 2)
        #expect(try copy(s) == s)
        // A preset changes up and down, and keeps the sideways choice.
        #expect(ScrollPreset.fast.applied(to: s).sideways == s.sideways && ScrollPreset.matching(ScrollPreset.fast.applied(to: s)) == .fast)
        let fast = try #require({ var k = WheelKeys(); k[.fast] = .option; return k.plan(held: .option, settings: s) }())
        #expect(fast.settings.going(sideways: true).speed == 1.5)
    }
    @Test func eachDirectionGlidesItsOwnWay() {
        var s = SmoothScroller(); s.glide = 0.06; s.glideX = 0.5
        s.add(dx: 300, dy: 300)
        var x = 0, y = 0
        for _ in 0..<12 { let d = s.step(dt: 1 / 60); x += d.dx; y += d.dy }
        #expect(y > x + 50)
        while s.isActive { let d = s.step(dt: 1 / 60); x += d.dx; y += d.dy }
        #expect(x == 300 && y == 300)
    }
}

@Suite struct MouseTests {
    let a = MouseID(vendor: 1, product: 2), b = MouseID(vendor: 3, product: 4)
    private func config() -> AppConfig {
        var c = AppConfig()
        c.appProfiles = [Profile(name: "App", bundleID: "app", mappings: [Mapping(button: 3, trigger: .click, action: .system(.cut))])]
        c.addMouse(a, name: "A")
        var mine = c.profile(app: nil, mouse: a)
        mine.set([.click: .system(.copy), .hold: .system(.undo)], button: 3); mine.scroll = ScrollPreset.fast.settings
        c.setProfile(mine)
        return c
    }
    @Test func priority() throws {
        var c = config()
        func click(_ app: String?, _ m: MouseID?) -> Action? { c.resolved(for: app, mouse: m).actions(for: 3, held: [])?[.click] }
        #expect(click(nil, nil) == .system(.back) && click(nil, a) == .system(.copy) && click(nil, b) == .system(.back))
        // An app beats a mouse, and an app on a mouse beats both.
        #expect(click("app", a) == .system(.cut) && c.resolved(for: "app", mouse: a).actions(for: 3, held: [])?[.hold] == .system(.undo))
        var both = c.profile(app: c.appProfiles[0], mouse: a)
        #expect(both.mappings.isEmpty && both.bundleID == "app" && both.mouse == a)
        both.set([.click: .system(.paste)], button: 3); c.setProfile(both)
        #expect(click("app", a) == .system(.paste) && click("app", b) == .system(.cut) && click("app", nil) == .system(.cut))
        #expect(c.resolved(for: nil, mouse: a).scroll.speed == 2 && c.resolved(for: nil).scroll.speed == 1)
        c = try copy(c)
        #expect(click("app", a) == .system(.paste))
        // Nothing of its own left means nothing is kept.
        both.mappings = []; c.setProfile(both)
        #expect(c.mouseProfiles.count == 1)
        c.removeMouse(a)
        #expect(c.mice.isEmpty && c.mouseProfiles.isEmpty && click(nil, a) == .system(.back))
    }
    @Test func theInputThreadTellsMiceApart() {
        let s = config().inputSettings(front: "front", flipped: true)
        #expect(s.needsMouse && !AppConfig().inputSettings(front: nil, flipped: true).needsMouse)
        #expect(s.actions(for: 3, held: [], over: nil, mouse: a)?[.click] == .system(.copy) && s.actions(for: 3, held: [], over: nil)?[.click] == .system(.back))
        #expect(s.scrolling(over: "other", mouse: a).scroll.speed == 2 && s.scrolling(over: "other", mouse: b).scroll.speed == 1)
    }
    @Test func givingAButtonBackOnOneMouse() {
        var c = config(), mine = c.profile(app: nil, mouse: a)
        mine.set([.click: .passThrough], button: 3); c.setProfile(mine)
        #expect(c.resolved(for: nil, mouse: a).actions(for: 3, held: []) == nil && c.resolved(for: nil).actions(for: 3, held: []) != nil)
        // The app asks for the button again, just for what it sets.
        #expect(c.resolved(for: "app", mouse: a).actions(for: 3, held: []) == [.click: .system(.cut)])
    }
    @Test func pointer() {
        var c = config()
        #expect(c.pointer(for: a) == PointerChoice())
        c.pointerSpeed = 3; c.acceleration = true
        c.mice[0].acceleration = false
        #expect(c.pointer(for: a) == PointerChoice(speed: 3, acceleration: false) && c.pointer(for: b) == PointerChoice(speed: 3, acceleration: true))
        c.mice[0].pointerSpeed = 7
        #expect(c.pointer(for: a).speed == 7 && c.pointer(for: nil).speed == 3)
    }
    @Test func removingAnAppClearsItOnEveryMouse() {
        var c = config(), both = c.profile(app: c.appProfiles[0], mouse: a)
        both.isOff = true; c.setProfile(both); #expect(c.resolved(for: "app", mouse: a).isOff && !c.resolved(for: "app").isOff)
        c.removeApp("app"); #expect(c.appProfiles.isEmpty && c.mouseProfiles.count == 1)
    }
}

@Suite struct OtherAppTests {
    @Test func smoothingIsLeftToRemoteDesktopsAndGames() {
        #expect(OtherApps.scrollsByItself("com.parallels.desktop.console", category: nil) && OtherApps.scrollsByItself("x", category: "public.app-category.action-games"))
        #expect(OtherApps.scrollsByItself("x", category: "public.app-category.games") && !OtherApps.scrollsByItself("com.apple.Safari", category: "public.app-category.productivity"))
        var c = AppConfig()
        var s = c.inputSettings(front: "x", flipped: true, scrollsByItself: ["x"])
        #expect(!s.scrolling(over: "x").scroll.smooth && !s.front().scroll.smooth && s.scrolling(over: "y").scroll.smooth && s.scrollingNeedsApp)
        #expect(s.actions(for: 3, held: [], over: "x") != nil)
        // Choosing scrolling for that app takes over.
        c.appProfiles = [Profile(name: "X", bundleID: "x", scroll: ScrollSettings())]
        s = c.inputSettings(front: "x", flipped: true, scrollsByItself: ["x"])
        #expect(s.scrolling(over: "x").scroll.smooth)
    }
    @Test func mouseAppsAreNamed() {
        #expect(OtherApps.mouseApps(running: [("com.caldis.Mos", "Mos"), ("com.logi.cp-dev-mgr", "logioptionsplus_agent"), ("com.apple.finder", "Finder"), (nil, nil)]) == ["Mos", "Logi Options+"])
        #expect(OtherApps.mouseApps(running: [("com.nuebling.mac-mouse-fix.helper", "Helper")]) == ["Mac Mouse Fix"])
        #expect(OtherApps.mouseApps(running: [("com.vijayrajdev.scurry", "Scurry")]).isEmpty)
    }
}

@Suite struct SnapExtraTests {
    let one = CGRect(x: 0, y: 25, width: 1200, height: 900), two = CGRect(x: 1200, y: 0, width: 600, height: 450)
    private func f(_ p: SnapPosition, step: Int = 0, _ w: CGRect = CGRect(x: 100, y: 100, width: 300, height: 300), gap: CGFloat = 0) -> CGRect? {
        SnapGeometry.frame(p, step: step, window: w, screens: [one, two], gap: gap)
    }
    @Test func newSizes() {
        #expect(f(.leftTwoThirds) == CGRect(x: 0, y: 25, width: 800, height: 900) && f(.rightTwoThirds)!.minX.rounded() == 400)
        #expect(f(.bottomRightSixth)!.integral == CGRect(x: 800, y: 475, width: 400, height: 450))
        #expect(f(.leftHalf, step: 1)!.width.rounded() == 800 && f(.leftHalf, step: 2)!.width.rounded() == 400 && f(.leftHalf, step: 3) == f(.leftHalf))
        #expect(f(.rightHalf, step: 2)!.minX.rounded() == 800 && f(.bottomHalf, step: 1)!.maxY.rounded() == 925)
    }
    @Test func gaps() {
        let l = f(.leftHalf, gap: 10)!, r = f(.rightHalf, gap: 10)!
        #expect(l == CGRect(x: 10, y: 35, width: 585, height: 880) && r.minX - l.maxX == 10 && r.maxX == 1190)
        #expect(f(.maximize, gap: 10) == one.insetBy(dx: 10, dy: 10))
    }
    @Test func otherDisplaysKeepTheShare() {
        let half = CGRect(x: 600, y: 25, width: 600, height: 900)
        let there = f(.nextDisplay, half)!
        #expect(there == CGRect(x: 1500, y: 0, width: 300, height: 450) && f(.previousDisplay, there) == half)
        // Too big or hanging off the edge still ends up in view.
        #expect(two.contains(f(.nextDisplay, CGRect(x: -200, y: 500, width: 1500, height: 900))!))
        #expect(SnapGeometry.frame(.nextDisplay, window: half, screens: [one]) == nil)
    }
    @Test func windowsThatWontShrinkStayOnScreen() {
        let right = f(.rightThird)!
        #expect(SnapGeometry.settle(CGSize(width: 700, height: 900), target: right, screen: one) == CGPoint(x: 500, y: 25))
        #expect(SnapGeometry.settle(CGSize(width: 700, height: 900), target: f(.leftThird)!, screen: one) == CGPoint(x: 0, y: 25))
        #expect(SnapGeometry.settle(CGSize(width: 400, height: 500), target: f(.bottomLeft)!, screen: one).y == 425)
    }
    @Test func cyclesAndRestores() {
        var m = SnapMemory<Int>(); let start = CGRect(x: 7, y: 90, width: 333, height: 222)
        var now = start
        for want in [0, 1, 2, 0] {
            let step = m.step(.leftHalf, window: 1, frame: now, cycles: true); #expect(step == want)
            let to = f(.leftHalf, step: step, now)!; m.snapped(1, from: now, to: to, .leftHalf, step: step); now = to
        }
        #expect(m.step(.rightHalf, window: 1, frame: now, cycles: true) == 0 && m.step(.leftHalf, window: 1, frame: now, cycles: false) == 0)
        #expect(m.original(1, frame: now) == start && m.original(2, frame: now) == nil)
        // Moved by hand since, so that's the place to go back to next time.
        let moved = now.offsetBy(dx: 50, dy: 0)
        #expect(m.original(1, frame: moved) == nil)
        m.snapped(1, from: moved, to: one, .maximize, step: 0); #expect(m.original(1, frame: one) == moved)
        for i in 2..<200 { m.snapped(i, from: start, to: one, .maximize, step: 0) }
        #expect(m.original(1, frame: one) == nil && m.original(199, frame: one) == start)
    }
    @Test func aimingWaitsForTheButton() {
        var t = GestureTiming(); t.aimsSnaps = true
        let actions: [Trigger: Action] = [.dragLeft: .snap(.leftHalf), .dragRight: .snap(.rightHalf), .dragUp: .system(.volumeUp)]
        var r = ButtonRecognizer(actions: actions, timing: t)
        _ = r.down(at: 0); #expect(r.moved(dx: -50, dy: 0) == [.aim(.dragLeft)] && r.isDragging && r.moved(dx: -5, dy: 0) == [])
        #expect(r.moved(dx: 120, dy: 0) == [.aim(.dragRight)] && r.up(at: 1) == [.aim(nil), .trigger(.dragRight)] && r.isIdle)
        // Back to the start and letting go does nothing.
        _ = r.down(at: 2); _ = r.moved(dx: -50, dy: 0); #expect(r.moved(dx: 45, dy: 0) == [.aim(nil)] && r.up(at: 3) == [.aim(nil)])
        // Everything else acts at once, as before.
        _ = r.down(at: 4); #expect(r.moved(dx: 0, dy: -50) == [.trigger(.dragUp)]); _ = r.up(at: 5)
        var plain = ButtonRecognizer(actions: actions, timing: GestureTiming())
        _ = plain.down(at: 0); #expect(plain.moved(dx: -50, dy: 0) == [.trigger(.dragLeft)])
    }
}

@Suite struct BackupTests {
    private func busy() -> AppConfig {
        var c = AppConfig()
        c.defaultProfile.set([.click: .openApp(path: "/Applications/A.app", bundleID: "a"), .hold: .macro([MacroStep(action: .typeText("hi")), MacroStep(action: .shortcut(name: "S"))]),
                              .doubleClick: .openWebsite("https://apple.com"), .dragUp: .openFile(path: "/tmp")], button: 3)
        c.addMouse(MouseID(vendor: 1, product: 1), name: "M"); c.snapGap = 12; c.acceleration = false; c.snapPreview = true; c.snapCycles = false
        return c
    }
    @Test func roundTrip() throws {
        let c = busy(), dir = folder(); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("s.json"); try SettingsFile.write(c, to: url)
        #expect(try SettingsFile.read(url) == c)
        #expect(c.everyAction.contains(.typeText("hi")) && c.everyAction.contains(.shortcut(name: "S")))
    }
    @Test func badFilesAreRefused() throws {
        func problem(_ s: String) -> SettingsFile.Problem? { do { _ = try SettingsFile.read(Data(s.utf8)); return nil } catch { return error as? SettingsFile.Problem } }
        #expect(problem("") == .unreadable && problem("{}") == .unreadable && problem("[1,2]") == .unreadable && problem(#"{"version":99}"#) == .newer)
        let good = String(decoding: try JSONEncoder.pretty.encode(busy()), as: UTF8.self)
        #expect(problem(good) == nil && problem(String(good.dropLast(40))) == .unreadable && problem(good.replacingOccurrences(of: "openWebsite", with: "runScript")) == .unreadable)
        #expect(throws: SettingsFile.Problem.unreadable) { try SettingsFile.read(URL(fileURLWithPath: "/nowhere.json")) }
    }
    @Test func wildNumbersAreBroughtBack() throws {
        var c = AppConfig(); c.pointerSpeed = 1e9; c.defaultProfile.scroll!.speed = 1e9; c.defaultProfile.scroll!.smoothness = -4
        c.defaultProfile.mappings.append(Mapping(button: 0, trigger: .click, action: .disabled))
        let r = try SettingsFile.read(JSONEncoder().encode(c))
        #expect(r.pointerSpeed == 19 && r.defaultProfile.scroll!.speed == 4 && r.defaultProfile.scroll!.smoothness == 0 && !r.defaultProfile.mappings.contains { $0.button < 2 })
    }
    @Test func differencesAreNamed() {
        let a = AppConfig(); var b = AppConfig()
        // The same settings made twice differ only in hidden identifiers.
        #expect(b.differences(from: a).isEmpty)
        b.defaultProfile.scroll!.speed = 2; b.pointerSpeed = 3; b.snapGap = 5
        #expect(b.differences(from: a) == [.scrolling, .pointer, .snapping])
        b = a; b.defaultProfile.set([.click: .system(.copy)], button: 3); b.appProfiles = [Profile(name: "X", bundleID: "x")]; b.holdsPointer = false
        #expect(b.differences(from: a) == [.buttons, .apps, .gestures])
        #expect(busy().differences(from: a).contains(.mice) && busy().differences(from: busy()).isEmpty)
    }
    @Test func earlierVersions() throws {
        let dir = folder(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = ConfigStore(url: dir.appendingPathComponent("config.json")); var c = AppConfig(); let now = Date()
        func save(_ speed: Double) throws { c.pointerSpeed = speed; try store.save(c) }
        try save(1); #expect(store.earlierVersions().isEmpty)
        try save(2); #expect(store.earlierVersions().count == 1)
        // Dragging a slider doesn't push out the older ones.
        for i in 3..<20 { try save(Double(i)) }; #expect(store.earlierVersions().count == 1)
        #expect(try SettingsFile.read(store.earlierVersions()[0].url).pointerSpeed == 1)
        for i in 1...9 { try save(Double(i) + 0.5); store.keepVersion(always: i % 2 == 0, now: now.addingTimeInterval(Double(i) * 4000)) }
        #expect(store.earlierVersions().count == 5)
        #expect(try SettingsFile.read(store.earlierVersions()[0].url).pointerSpeed == 9.5)
        let n = store.earlierVersions()[0].date; store.keepVersion(always: true, now: now.addingTimeInterval(90_000)); #expect(store.earlierVersions()[0].date == n)
        let mode = try FileManager.default.attributesOfItem(atPath: store.earlierVersions()[0].url.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }
    @Test func olderAppButtonsStillLoad() throws {
        let old = try JSONDecoder().decode(Action.self, from: Data(#"{"openApp":{"path":"/Applications/Safari.app"}}"#.utf8))
        #expect(old == .openApp(path: "/Applications/Safari.app"))
        var c = AppConfig(); c.defaultProfile.set([.click: .macro([MacroStep(action: old)]), .hold: old], button: 3)
        c.changeActions { if case .openApp(let p, nil) = $0 { .openApp(path: p, bundleID: "id") } else { $0 } }
        #expect(c.everyAction.filter { $0 == .openApp(path: "/Applications/Safari.app", bundleID: "id") }.count == 2)
    }
}

@Suite struct OpeningAndTypingTests {
    @Test func onlyWebAddresses() {
        #expect(Website.url("apple.com")?.absoluteString == "https://apple.com" && Website.url(" http://a.b/c?d=e ")?.absoluteString == "http://a.b/c?d=e")
        for bad in ["", "hello", "file:///etc/passwd", "javascript:alert(1)", "shortcuts://run-shortcut?name=x", "a b.com", "https://"] { #expect(Website.url(bad) == nil, "\(bad)") }
    }
    @Test func textIsSentWhole() {
        let text = "Dear all,\n\tSee you at 5 👩‍👩‍👧‍👦👩‍👩‍👧‍👦👩‍👩‍👧‍👦 – naïve? ஸ்க்ரீ"
        let pieces = Typing.pieces(text)
        #expect(pieces.map { switch $0 { case .text(let t): t; case .key(36): "\n"; default: "\t" } }.joined() == text)
        #expect(pieces.contains(.key(36)) && pieces.contains(.key(48)))
        #expect(pieces.allSatisfy { if case .text(let t) = $0 { t.utf16.count <= 20 } else { true } })
        #expect(Typing.pieces(String(repeating: "a", count: 9000)).count == Typing.limit / 20)
    }
}

@Suite struct UpdateTests {
    @Test func versionsCompareAsNumbers() throws {
        func v(_ s: String) throws -> AppVersion { try #require(AppVersion(s)) }
        #expect(try v("2.10.0") > v("2.9.9") && v("v2.4") == v("2.4.0") && v("3") > v("2.99.99") && v("2.4.0.1") > v("2.4.0"))
        #expect(try v("v2.4").description == "2.4.0")
        for bad in ["", "v", "2.", ".2", "2.4-beta", "2.4.0.1.5", "٢.٤", "-1.0", "2 .4", "99999999999999999999999"] { #expect(AppVersion(bad) == nil, "\(bad)") }
    }
    @Test func onlyFinishedReleasesCount() {
        func read(_ s: String) -> String? { Updates.version(in: Data(s.utf8))?.description }
        #expect(read(#"{"tag_name":"v2.5.0","draft":false,"prerelease":false,"html_url":"https://example.com"}"#) == "2.5.0")
        #expect(read(#"{"tag_name":"v2.5.0","prerelease":true}"#) == nil && read(#"{"tag_name":"v2.5.0","draft":true}"#) == nil)
        #expect(read(#"{"message":"rate limited"}"#) == nil && read("<html>") == nil && read(#"{"tag_name":"latest"}"#) == nil)
        #expect(Updates.version(in: Data(count: 1_000_001)) == nil)
    }
    @Test func askedOnceADay() {
        let now = Date()
        #expect(Updates.isDue(last: nil, now: now) && !Updates.isDue(last: now.addingTimeInterval(-3600), now: now))
        #expect(Updates.isDue(last: now.addingTimeInterval(-86_400), now: now) && Updates.isDue(last: now.addingTimeInterval(500), now: now))
    }
}
