import Foundation

/// Reads a settings file somebody chose, without trusting it.
public enum SettingsFile {
    public enum Problem: Error, Equatable { case unreadable, tooBig, newer }
    static let limit = 2_000_000

    public static func read(_ url: URL) throws -> AppConfig {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { throw Problem.unreadable }
        guard size <= limit else { throw Problem.tooBig }
        guard let data = try? Data(contentsOf: url) else { throw Problem.unreadable }
        return try read(data)
    }
    public static func read(_ data: Data) throws -> AppConfig {
        struct Version: Decodable { var version: Int }
        if let v = try? JSONDecoder().decode(Version.self, from: data).version, v > AppConfig().version { throw Problem.newer }
        guard let config = try? JSONDecoder().decode(AppConfig.self, from: data) else { throw Problem.unreadable }
        return config.sanitized()
    }
    public static func write(_ config: AppConfig, to url: URL) throws { try PrivateFile.write(JSONEncoder.pretty.encode(config), to: url, makingFolder: false) }
}

extension AppConfig {
    /// Brings numbers from a file back into the ranges the app offers.
    func sanitized() -> AppConfig {
        func fit(_ v: Double, _ r: ClosedRange<Double>) -> Double { min(max(v, r.lowerBound), r.upperBound) }
        func speed(_ v: Double?) -> Double? { v.map { fit($0, 0.1...PointerGain.speed(PointerGain.range.upperBound)) } }
        var c = self
        c.pointerSpeed = speed(c.pointerSpeed); c.snapGap = c.snapGap; c.displays = c.displays.sanitized(); c.keyboard = c.keyboard.sanitized(); c.trackpad = c.trackpad.sanitized(); c.logitech = c.logitech.sanitized()
        for i in c.mice.indices { c.mice[i].pointerSpeed = speed(c.mice[i].pointerSpeed) }
        func clean(_ p: Profile) -> Profile {
            var p = p
            p.brightness = p.brightness.flatMap { $0.isFinite ? fit($0, 0...1) : nil }
            p.mappings.removeAll { $0.button < 2 || $0.button > 31 }
            if var s = p.scroll {
                s.speed = fit(s.speed, 0.25...4); s.smoothness = fit(s.smoothness, 0...1)
                if var x = s.sideways { x.speed = fit(x.speed, 0.25...4); x.smoothness = fit(x.smoothness, 0...1); s.sideways = x }
                p.scroll = s
            }
            return p
        }
        c.defaultProfile = clean(c.defaultProfile); c.appProfiles = c.appProfiles.map(clean); c.mouseProfiles = c.mouseProfiles.map(clean)
        return c
    }

    public var allProfiles: [Profile] { [defaultProfile] + appProfiles + mouseProfiles }

    /// Every action, with the steps of macros on their own as well.
    public var everyAction: [Action] {
        (allProfiles.flatMap(\.mappings).map(\.action) + keyboard.actions + trackpad.actions).flatMap { a -> [Action] in
            if case .macro(let steps) = a { return [a] + steps.map(\.action) }
            return [a]
        }
    }

    public mutating func changeActions(_ change: (Action) -> Action) {
        func all(_ a: Action) -> Action {
            guard case .macro(let steps) = a else { return change(a) }
            return .macro(steps.map { var s = $0; s.action = change(s.action); return s })
        }
        func edit(_ p: inout Profile) { for i in p.mappings.indices { p.mappings[i].action = all(p.mappings[i].action) } }
        edit(&defaultProfile)
        for i in appProfiles.indices { edit(&appProfiles[i]) }
        for i in mouseProfiles.indices { edit(&mouseProfiles[i]) }
        var k = keyboard
        for i in k.shortcuts.indices { k.shortcuts[i].action = all(k.shortcuts[i].action) }
        for i in k.shortcuts.indices { k.shortcuts[i].held = k.shortcuts[i].held.map(all) }
        for i in k.layer.indices { k.layer[i].action = all(k.layer[i].action); k.layer[i].held = k.layer[i].held.map(all) }
        for i in k.sequences.indices { k.sequences[i].action = all(k.sequences[i].action) }
        k.tapped = k.tapped.map(all)
        keyboard = k
        var t = trackpad; t.changeActions(all); trackpad = t
    }

    /// The parts that differ, for showing before a file replaces these settings.
    public enum Part: CaseIterable, Sendable { case buttons, scrolling, pointer, apps, mice, gestures, snapping, displays, keyboard, trackpad, logitech }
    public func differences(from old: AppConfig) -> [Part] {
        func plain(_ p: Profile) -> Set<Mapping> { Set(p.mappings.map { var m = $0; m.id = Self.noID; return m.withoutStepIDs }) }
        func same(_ a: [Profile], _ b: [Profile]) -> Bool {
            a.count == b.count && zip(a, b).allSatisfy { $0.bundleID == $1.bundleID && $0.mouse == $1.mouse && $0.isOff == $1.isOff && $0.scroll == $1.scroll && $0.brightness == $1.brightness && plain($0) == plain($1) }
        }
        return Part.allCases.filter {
            switch $0 {
            case .buttons: plain(defaultProfile) != plain(old.defaultProfile) || hasSideButtons != old.hasSideButtons
            case .scrolling: defaultProfile.scroll != old.defaultProfile.scroll || wheelKeys != old.wheelKeys
            case .pointer: pointerSpeed != old.pointerSpeed || acceleration != old.acceleration
            case .apps: !same(appProfiles, old.appProfiles)
            case .mice: mice != old.mice || !same(mouseProfiles, old.mouseProfiles)
            case .gestures: gestures != old.gestures || holdsPointer != old.holdsPointer || showsGestures != old.showsGestures || spacesFollow != old.spacesFollow
            case .snapping: snapsUnderPointer != old.snapsUnderPointer || snapGap != old.snapGap || snapCycles != old.snapCycles || snapPreview != old.snapPreview
            case .displays: displays != old.displays
            case .keyboard: keyboard != old.keyboard
            case .trackpad: trackpad != old.trackpad
            case .logitech: logitech != old.logitech
            }
        }
    }
    private static let noID = UUID()
}
private extension Mapping {
    var withoutStepIDs: Mapping {
        guard case .macro(let steps) = action else { return self }
        var m = self
        m.action = .macro(steps.map { var s = $0; s.id = m.id; return s })
        return m
    }
}

extension ConfigStore {
    static let keeps = 5
    /// How much time has to pass between the versions kept while someone is trying things out.
    static let spacing = 3600.0
    var backups: URL { url.deletingLastPathComponent().appendingPathComponent("Earlier versions") }

    /// Newest first.
    public func earlierVersions() -> [(date: Date, url: URL)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { f in
            guard f.pathExtension == "json", let t = Double(f.deletingPathExtension().lastPathComponent) else { return nil }
            return (Date(timeIntervalSince1970: t / 1000), f)
        }.sorted { $0.date > $1.date }
    }

    /// Sets the saved file aside before it's replaced. `always` is for big changes, such as an import.
    public func keepVersion(always: Bool, now: Date = Date()) {
        guard let data = try? Data(contentsOf: url) else { return }
        let old = earlierVersions()
        if let last = old.first {
            guard always || now.timeIntervalSince(last.date) >= Self.spacing, (try? Data(contentsOf: last.url)) != data else { return }
        }
        try? PrivateFile.write(data, to: backups.appendingPathComponent("\(Int(now.timeIntervalSince1970 * 1000)).json"))
        for extra in earlierVersions().dropFirst(Self.keeps) { try? FileManager.default.removeItem(at: extra.url) }
    }
}
