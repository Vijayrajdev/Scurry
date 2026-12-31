import CryptoKit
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
    @Test func dragFiresOncePerPress() {
        var r = ButtonRecognizer(available: [.click, .dragLeft, .dragDown])
        _ = r.down(at: 0)
        #expect(r.moved(dx: -30, dy: 5).isEmpty)
        #expect(r.moved(dx: -30, dy: 5) == [.trigger(.dragLeft)])
        #expect(r.moved(dx: -300, dy: 0).isEmpty)
        #expect(r.up(at: 1).isEmpty)
        _ = r.down(at: 2)
        #expect(r.moved(dx: 0, dy: 60) == [.trigger(.dragDown)])
    }
}

@Suite struct LicenseTests {
    let key = Curve25519.Signing.PrivateKey()
    let device = DeviceCode.make(from: "TEST"), now = Date(timeIntervalSince1970: 1_800_000_000)
    var pub: String { key.publicKey.rawRepresentation.base64EncodedString() }
    func issue(days: Double? = 30) throws -> Data {
        try LicenseCodec.sign(License(name: "A", device: device, issued: now, expires: days.map { now.addingTimeInterval($0 * 86400) }), with: key)
    }
    @Test func validLicencePasses() throws {
        #expect(try LicenseCodec.verify(issue(), publicKey: pub, device: device, now: now).get().name == "A")
        #expect(try LicenseCodec.verify(issue(days: nil), publicKey: pub, device: device, now: .distantFuture).get().expires == nil)
    }
    @Test func rejections() throws {
        let data = try issue()
        let other = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()
        #expect(LicenseCodec.verify(data, publicKey: other, device: device, now: now) == .failure(.badSignature))
        #expect(LicenseCodec.verify(data, publicKey: "", device: device, now: now) == .failure(.badSignature))
        #expect(LicenseCodec.verify(data, publicKey: pub, device: DeviceCode.make(from: "B"), now: now) == .failure(.wrongDevice))
        #expect(LicenseCodec.verify(data, publicKey: pub, device: device, now: now.addingTimeInterval(31 * 86400)) == .failure(.expired))
        #expect(LicenseCodec.verify(data, publicKey: pub, device: device, now: now.addingTimeInterval(-3 * 86400)) == .failure(.expired))
        #expect(LicenseCodec.verify(Data("x".utf8), publicKey: pub, device: device, now: now) == .failure(.unreadable))
    }
    @Test func editedPayloadFails() throws {
        var env = try JSONDecoder().decode(LicenseCodec.Envelope.self, from: issue())
        env.payload = Data(String(decoding: env.payload, as: UTF8.self).replacingOccurrences(of: "\"A\"", with: "\"B\"").utf8)
        #expect(LicenseCodec.verify(try JSONEncoder().encode(env), publicKey: pub, device: device, now: now) == .failure(.badSignature))
    }
    @Test func deviceCodeFormat() { #expect(DeviceCode.isWellFormed(device)); #expect(!DeviceCode.isWellFormed("nope")) }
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
        #expect(SnapGeometry.frame(.nextDisplay, window: onB, screens: [a, b]) == CGRect(x: 300, y: 275, width: 400, height: 300))
        #expect(SnapGeometry.frame(.maximize, window: onB, screens: []) == nil)
        #expect(SnapGeometry.flip(CGRect(x: 0, y: 0, width: 10, height: 90), primaryHeight: 100).minY == 10)
    }
}

@Suite struct OwnerTests {
    let device = DeviceCode.make(from: "TEST")
    @Test func requestToApprovalRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let vault = OwnerVault(folder: dir)
        #expect(throws: OwnerVault.Problem.self) { try vault.publicKey() }
        try vault.createKey()
        #expect(throws: OwnerVault.Problem.self) { try vault.createKey() }

        let sent = "Hi! Please approve me: \(TextCode.encode(ApprovalRequest(name: "Asha", device: device)!))\nThanks"
        let request = try #require(TextCode.decodeRequest(sent))
        #expect(request.name == "Asha")
        let reply = "Here you go \(try vault.approve(request, days: 30).record.code) enjoy"
        let file = try #require(TextCode.decodeLicense(reply))
        #expect(try LicenseCodec.verify(file, publicKey: vault.publicKey(), device: device, now: Date()).get().name == "Asha")
        try vault.approve(request, days: nil)
        #expect(try vault.history().count == 2)

        try Data("{".utf8).write(to: vault.historyURL)
        #expect(throws: OwnerVault.Problem.self) { try vault.approve(request, days: 1) }
    }
    @Test func badRequestsAreRejected() throws {
        #expect(ApprovalRequest(name: "  ", device: device) == nil)
        #expect(ApprovalRequest(name: "A", device: "1234") == nil)
        #expect(ApprovalRequest(name: "A\nB", device: device)?.name == "A B")
        let forged = Data(#"{"name":"A","device":"../../x"}"#.utf8).base64EncodedString()
        #expect(TextCode.decodeRequest("SCURRY-REQUEST:" + forged) == nil)
        #expect(TextCode.decodeRequest("hello") == nil)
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

@Suite struct RemovalTests {
    let device = DeviceCode.make(from: "A"), now = Date(timeIntervalSince1970: 1_800_000_000)
    func vault() throws -> OwnerVault {
        let v = OwnerVault(folder: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)); try v.createKey(); return v
    }
    @Test func linksCarryRequestsAndApprovals() throws {
        let v = try vault(); defer { try? FileManager.default.removeItem(at: v.folder) }
        for name in ["Asha", "Zoë 🐭??>>", "அருண்"] {
            let r = try #require(ApprovalRequest(name: name, device: device, email: " a.b+c@example.com "))
            #expect(r.email == "a.b+c@example.com")
            #expect(TextCode.decodeRequest("Hi,\n\(TextCode.link(r))\nThanks!") == r)
            let link = try #require(try v.approve(r, days: 30, now: now).record.link)
            #expect(link.count < 700); #expect(URL(string: link) != nil)
            for text in [link, "Click <\(link)>.", link.replacingOccurrences(of: "https://vijayrajdev.github.io/Scurry/#approval=", with: "scurry://approval/")] {
                let file = try #require(TextCode.decodeLicense(text))
                #expect(try LicenseCodec.verify(file, publicKey: v.publicKey(), device: device, now: now).get().name == name)
            }
            #expect(TextCode.decodeRequest(link) == nil)
        }
    }
    @Test(arguments: ["a@b", "a b@c.com", "a@b.com?bcc=x@y.com", "a@b.com,c@d.com", "a@b.com\nBcc: x@y.com", ""])
    func badReplyAddressesAreDropped(address: String) { #expect(ApprovalRequest(name: "A", device: device, email: address)?.email == nil) }

    @Test func removingAndAllowingAgain() throws {
        let v = try vault(); defer { try? FileManager.default.removeItem(at: v.folder) }
        let r = try #require(ApprovalRequest(name: "A", device: device)), pub = try v.publicKey()
        let first = try v.approve(r, days: 30, now: now).record.license, second = try v.approve(r, days: 30, now: now + 60).record.license
        var people = ApprovedPerson.list(try v.history(), removed: try v.removedIDs())
        #expect(people.count == 1); #expect(people[0].record.license == second); #expect(!people[0].isRemoved)
        try v.setRemoved(true, licenses: people[0].licenseIDs)
        #expect(try !v.removalsArePublished())
        let sent = try v.signedRemovals(now: now)
        let list = try #require(RemovalList.verified(sent.data, publicKey: pub))
        for l in [first, second] { #expect(RemovalPolicy.problem(for: l, list: list, lastCheck: now, now: now) == .removed) }
        try v.markPublished(issued: sent.issued); #expect(try v.removalsArePublished())
        // A new approval works at once, and allowing someone again clears the old ones.
        let third = try v.approve(r, days: 30, now: now + 120).record.license
        #expect(RemovalPolicy.problem(for: third, list: list, lastCheck: now, now: now) == nil)
        try v.setRemoved(false, licenses: [first.id, second.id])
        // A change made while an older list was being sent still counts as unpublished.
        try v.markPublished(issued: sent.issued); #expect(try !v.removalsArePublished())
        let next = try v.signedRemovals(now: now - 9999)
        #expect(next.issued > sent.issued)
        #expect(RemovalList.verified(next.data, publicKey: pub)?.ids == [])
        people = ApprovedPerson.list(try v.history(), removed: try v.removedIDs()); #expect(!people[0].isRemoved)
    }
    @Test func forgedListsAreIgnored() throws {
        let key = Curve25519.Signing.PrivateKey(), pub = key.publicKey.rawRepresentation.base64EncodedString()
        let list = RemovalList(issued: 1, ids: ["x"])
        #expect(RemovalList.verified(try list.signed(with: key), publicKey: pub) == list)
        #expect(RemovalList.verified(try list.signed(with: Curve25519.Signing.PrivateKey()), publicKey: pub) == nil)
        // A licence can't pose as a list.
        #expect(RemovalList.verified(try LicenseCodec.sign(License(name: "A", device: device, issued: now, expires: nil), with: key), publicKey: pub) == nil)
        #expect(RemovalList.verified(Data("404: Not Found".utf8), publicKey: pub) == nil)
    }
    @Test func worksOfflineForTwoWeeks() {
        let l = License(name: "A", device: device, issued: now, expires: nil)
        #expect(RemovalPolicy.problem(for: l, list: nil, lastCheck: now, now: now + 13 * 86_400) == nil)
        #expect(RemovalPolicy.problem(for: l, list: nil, lastCheck: now, now: now + 15 * 86_400) == .needsCheck)
    }
}
