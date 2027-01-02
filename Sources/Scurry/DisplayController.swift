import AppKit
import Combine
import ScurryCore
import SwiftUI
import os

/// One connected display, as it is now.
struct Screen: Identifiable, Equatable {
    enum Control: Equatable {
        /// The monitor's own controls, a drawn cover, or the MacBook's own screen.
        case hardware, software, mac
        /// Mirrored, and without controls. A cover would darken the other display too.
        case none
    }
    var id: CGDirectDisplayID { display }
    var display: CGDirectDisplayID, monitor: MonitorID, name: String
    var isBuiltIn = false, isMirrored = false
    var control = Control.none
    var values: [DDC.Control: DDC.Value] = [:]
    var levels = DisplayLevels()
    var isMuted = false
    var canDim: Bool { !isMirrored && control != .software }
}

/// Finds displays and changes them. Nothing here runs on the mouse's thread, and nothing here can stop the mouse.
@MainActor final class DisplayController: ObservableObject {
    enum SyncState: Equatable { case off, inSync, changedByYou, paused, nothingToControl }
    enum Look { case glance, returned }

    @Published private(set) var screens: [Screen] = []
    @Published private(set) var sync = SyncState.off
    @Published private(set) var isLooking = false
    @Published private(set) var otherApps: [String] = []
    @Published private(set) var black: Set<CGDirectDisplayID> = []
    @Published private(set) var lit: CGDirectDisplayID?
    @Published private(set) var activePreset: String?
    /// While someone tunes a monitor, nothing else may change it.
    var isTuning = false { didSet { if oldValue, !isTuning { settle() } } }

    private unowned let model: AppModel
    private var links: [CGDirectDisplayID: MonitorLink] = [:]
    private let covers = ScreenCovers(), bar = LevelBar()
    /// Displays Scurry has disconnected, and their names.
    @Published private(set) var off: [CGDirectDisplayID: String] = [:]
    private var sharp: [CGDirectDisplayID: VirtualScreen] = [:]
    let extra = ExtraLightController()
    private var keys: MediaKeys!
    private var rescueKey: RescueKey!
    private var looking: Task<Void, Never>?, glides: [CGDirectDisplayID: Task<Void, Never>] = [:]
    private var timer: Timer?
    private var macLevel: Double?, frontBrightness: Double?
    private var returnedAt = Date(), seen: Set<CGDirectDisplayID> = []
    private var speaker: Speaker.Output?
    private var observers: [NSObjectProtocol] = []
    /// For the keys and the mouse, which ask from other threads.
    private struct Asked { var isOn = false, targets = DisplayTargets(), takesKeys = false, macHasVolume = false, step = LevelStep.usual }
    private let asked = OSAllocatedUnfairLock(initialState: Asked())

    init(model: AppModel) { self.model = model }

    var settings: DisplaySettings { get { model.config.displays } set { model.config.displays = newValue } }
    /// Working at all.
    var isActive: Bool { settings.isOn && !model.isPaused }
    var monitors: [Screen] { screens.filter { !$0.isBuiltIn } }
    var builtIn: Screen? { screens.first(where: \.isBuiltIn) }
    /// The ones with a brightness Scurry can change.
    var adjustable: [Screen] { screens.filter { $0.levels.brightness != nil } }
    private func screen(_ d: CGDirectDisplayID) -> Screen? { screens.first { $0.display == d } }
    private func update(_ d: CGDirectDisplayID, _ change: (inout Screen) -> Void) {
        guard let i = screens.firstIndex(where: { $0.display == d }) else { return }
        var s = screens[i]; change(&s)
        if s != screens[i] { screens[i] = s }
    }
    /// What's remembered about a monitor.
    func saved(_ s: Screen) -> MonitorSettings { settings[s.monitor] ?? MonitorSettings(id: s.monitor, name: s.name) }
    func remember(_ s: Screen, _ change: (inout MonitorSettings) -> Void) {
        var m = saved(s); change(&m)
        if settings[s.monitor] != m { settings[s.monitor] = m }
    }

    // MARK: Starting and stopping

    func start() {
        keys = MediaKeys { [weak self] key, isFine in self?.pressed(key, isFine) ?? false }
        rescueKey = RescueKey { [weak self] in self?.rescue() }
        covers.onClick = { [weak self] in self?.toggleBlackout($0) }
        let center = NotificationCenter.default, work = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.screensChanged() } })
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            observers.append(work.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.woke() } })
        }
        // A sleeping monitor shouldn't wake up black.
        observers.append(work.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.clearCovers(); self?.timer?.invalidate(); self?.timer = nil } })
        Speaker.watch { [weak self] in MainActor.assumeIsolated { self?.speakerChanged() } }
        speaker = Speaker.current()
        bringBackLeftOver()
        seen = Self.online()
        settingsChanged()
        if isActive { look(.returned, after: 0) }
    }

    /// Settings, pausing or permission changed.
    func settingsChanged() {
        if isActive {
            if screens.isEmpty, looking == nil, seen != [] { look(.returned, after: 0) }
        } else if !screens.isEmpty || looking != nil { stop() }
        lookAtApp()
        refreshAsked()
        refreshTimer()
        extra.want(isActive ? settings.extraBrightness : nil)
        for s in screens { dim(s) }
    }

    /// Gives every picture back. The monitors keep their own brightness, as if it had been set with their buttons.
    private func stop() {
        looking?.cancel(); looking = nil; isLooking = false
        let wasBorrowed = frontBrightness != nil || lit != nil
        clearCovers()
        reconnectAll(); removeSharp(); extra.stop()
        frontBrightness = nil
        if wasBorrowed { restoreNow() }
        glides.values.forEach { $0.cancel() }; glides = [:]
        for d in covers.displays(.dim) { covers.hide(.dim, d) }
        links.values.forEach { $0.close() }; links = [:]
        screens = []; sync = .off; activePreset = nil
    }
    /// For quitting. Anything only meant for a while is put back first.
    func shutDown() {
        timer?.invalidate(); keys?.stop(); rescueKey?.set(false)
        reconnectAll(); removeSharp(); extra.stop()
        glides.values.forEach { $0.cancel() }
        covers.hideAll()
        if frontBrightness != nil || lit != nil { lit = nil; frontBrightness = nil; restoreNow() }
    }
    private func restoreNow() {
        for s in monitors where s.control == .hardware { if let v = s.values[.brightness], let b = wanted(s) { links[s.display]?.finish([(.brightness, v.raw(b))]) } }
    }

    private static func online() -> Set<CGDirectDisplayID> {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        // Not the ones Scurry makes itself.
        return Set(ids.prefix(Int(n)).filter { CGDisplayVendorNumber($0) != VirtualScreen.vendor })
    }

    private func screensChanged() {
        // A picture nobody copies would be a screen that isn't there.
        for d in sharp.keys where !Self.online().contains(d) { sharp[d] = nil }
        if !off.isEmpty, Self.online().isEmpty { reconnectAll() }
        covers.refit(); black = Set(covers.displays(.black)); if let l = lit, !covers.has(.light, l) { lit = nil }
        guard isActive else { seen = Self.online(); return }
        let now = Self.online()
        if now != seen { seen = now; returnedAt = Date(); look(.returned, after: 2); return }
        // Moved by hand, and not by macOS while it sorts itself out.
        if Date().timeIntervalSince(returnedAt) > 15, settings.keepsLayout { keepLayout() }
        look(.glance, after: 0.5)
    }
    private func woke() {
        returnedAt = Date()
        if isActive { look(.returned, after: 2) }
        refreshTimer()
    }

    // MARK: Looking

    /// `glance` takes things as they are. `returned` puts back what was remembered.
    func look(_ why: Look, after delay: Double = 0) {
        guard isActive else { return }
        // Don't let a glance cut short a display coming back.
        if why == .glance, isLooking, links.isEmpty || returning { return }
        looking?.cancel()
        returning = why == .returned
        looking = Task {
            if delay > 0 { guard (try? await Task.sleep(for: .seconds(delay))) != nil else { return } }
            isLooking = true
            await find(why)
            // Monitors can take a while to wake up.
            for _ in 0..<2 where why == .returned && !Task.isCancelled && monitors.contains(where: { $0.control != .hardware && links[$0.display] != nil }) {
                guard (try? await Task.sleep(for: .seconds(3))) != nil else { return }
                await find(why)
            }
            guard !Task.isCancelled else { return }
            isLooking = false; returning = false; looking = nil
        }
    }
    private var returning = false
    /// When Scurry last changed each display. An answer asked for before that is already out of date.
    private var changedAt: [CGDirectDisplayID: Date] = [:]

    private func find(_ why: Look) async {
        let ids = Self.online().sorted()
        var found: [Screen] = [], outside: [CGDirectDisplayID] = []
        for d in ids {
            let id = MonitorID(vendor: CGDisplayVendorNumber(d), model: CGDisplayModelNumber(d), serial: CGDisplaySerialNumber(d))
            var s = Screen(display: d, monitor: id, name: "", isBuiltIn: CGDisplayIsBuiltin(d) != 0, isMirrored: CGDisplayIsInMirrorSet(d) != 0 && !DisplayMode.isSharpened(d))
            let own = CGDisplayMirrorsDisplay(d) == kCGNullDirectDisplay ? NSScreen.showing(d)?.localizedName : nil
            s.name = own ?? settings[id]?.name ?? (s.isBuiltIn ? L("Built-in display") : L("External display"))
            if let b = HiddenFunctions.brightness(d) { s.control = .mac; s.levels.brightness = b } else if !s.isBuiltIn { outside.append(d) }
            found.append(s)
        }
        if why == .returned || Set(links.keys) != Set(outside) {
            links.values.forEach { $0.close() }; links = [:]
            let cables = outside.isEmpty ? [] : await MonitorLink.all()
            guard !Task.isCancelled else { cables.forEach { $0.link.close() }; return }
            let pairs = EDID.match(outside.map { d in found.first { $0.display == d }!.monitor }, cables: cables.map { $0.edid?.id })
            for (i, d) in outside.enumerated() {
                guard let c = pairs[i] else { continue }
                links[d] = cables[c].link
                if let n = cables[c].edid?.name, let j = found.firstIndex(where: { $0.display == d }), found[j].name == L("External display") { found[j].name = n }
            }
        }
        let now = links, asked = Date()
        let values = await withTaskGroup(of: (CGDirectDisplayID, [DDC.Control: DDC.Value]).self) { group in
            for (d, link) in now { group.addTask { (d, await link.read(DDC.Control.allCases)) } }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        guard !Task.isCancelled else { return }
        for i in found.indices where !found[i].isBuiltIn && found[i].control != .mac {
            var v = values[found[i].display] ?? [:]; let remembered = settings[found[i].monitor]
            // One missed answer doesn't mean the monitor lost a control.
            if why == .glance, let s = screen(found[i].display), s.control == .hardware, now[s.display] != nil { v.merge(s.values) { new, _ in new } }
            found[i].values = v
            if let b = v[.brightness] {
                found[i].control = .hardware
                if let changed = changedAt[found[i].display], changed > asked.addingTimeInterval(-0.5), let s = screen(found[i].display), s.control == .hardware { found[i] = s; continue }
                found[i].levels = DisplayLevels(brightness: b.level, contrast: v[.contrast]?.level, volume: v[.volume]?.level)
                found[i].isMuted = v[.mute]?.now == 1
            } else if !found[i].isMirrored {
                found[i].control = .software
                found[i].levels.brightness = screen(found[i].display)?.levels.brightness ?? remembered?.levels.brightness ?? 1
            }
        }
        withAnimation(.smooth) { screens = found }
        for s in monitors where !isTuning {
            remember(s) { m in
                m.name = s.name
                // A control that didn't answer before couldn't be changed either, so this is still its first value.
                if !s.values.isEmpty { m.original = Dictionary(uniqueKeysWithValues: s.values.map { (Int($0.key.rawValue), $0.value.now) }).merging(m.original ?? [:]) { _, first in first } }
                // Changed with the monitor's own buttons, so that's the level to remember.
                if why == .glance, s.control == .hardware, frontBrightness == nil, lit != s.display, glides[s.display] == nil, changedAt[s.display].map({ $0 < asked.addingTimeInterval(-0.5) }) ?? true {
                    if m.levels.brightness != nil, settings.automatic != .follow { m.levels.brightness = s.levels.brightness }
                    if m.levels.contrast != nil { m.levels.contrast = s.levels.contrast }
                    if m.levels.volume != nil { m.levels.volume = s.levels.volume }
                }
            }
        }
        refreshAsked()
        if why == .returned { putBack() }
        settle()
    }

    /// Contrast, sound, colours and places, after sleep or reconnecting. Brightness follows in `settle`.
    private func putBack() {
        guard !isTuning else { return }
        for s in monitors {
            let m = saved(s)
            if s.control == .hardware {
                if let c = m.levels.contrast { send(.contrast, c, s) }
                if let v = m.levels.volume { send(.volume, v, s) }
                if let c = m.colours { setColours(c, s, saving: false) }
            }
            dim(s)
        }
        if settings.keepsLayout { restoreLayout() }
        restoreSharp()
    }

    // MARK: Brightness

    /// What a display's brightness should be now. nil leaves it alone.
    private func wanted(_ s: Screen) -> Double? {
        guard !s.isBuiltIn else { return nil }
        let m = saved(s)
        if lit == s.display { return 1 }
        if let frontBrightness { return m.within(frontBrightness) }
        if settings.automatic == .follow, let macLevel { return m.within((m.match ?? .guess).level(macLevel)) }
        return m.levels.brightness.map(m.within)
    }
    /// Moves every display to where it should be.
    private func settle() {
        guard isActive, !isTuning else { return }
        for s in monitors { if let b = wanted(s), let now = s.levels.brightness, abs(b - now) > 0.004 { glide(s, to: b) } }
        refreshSync()
    }
    private func glide(_ s: Screen, to level: Double) {
        glides[s.display]?.cancel()
        let steps = LevelGlide.steps(from: s.levels.brightness ?? level, to: level)
        glides[s.display] = Task { [weak self] in
            for (i, v) in steps.enumerated() {
                if i > 0 { guard (try? await Task.sleep(for: .milliseconds(110))) != nil else { return } }
                guard !Task.isCancelled else { return }
                self?.put(v, on: s.display)
            }
            self?.glides[s.display] = nil
        }
    }
    /// Changes the light itself.
    private func put(_ level: Double, on d: CGDirectDisplayID) {
        guard let s = screen(d) else { return }
        update(d) { $0.levels.brightness = level }
        changedAt[d] = Date()
        switch s.control {
        case .hardware: if let v = s.values[.brightness] { links[d]?.change(.brightness, to: v.raw(level)) }
        case .software: if let s = screen(d) { dim(s) }
        case .mac: HiddenFunctions.setBrightness(d, level)
        case .none: break
        }
    }
    private func dim(_ s: Screen) {
        guard isActive, !s.isMirrored else { covers.hide(.dim, s.display); return }
        let light = s.control == .software ? 1 - Dimming.cover(brightness: s.levels.brightness ?? 1) : 1
        covers.dim(s.display, 1 - light * (1 - (s.isBuiltIn || lit == s.display ? 0 : saved(s).levels.dimming ?? 0)))
    }

    /// Someone chose this level.
    func setBrightness(_ level: Double, _ s: Screen, showsBar: Bool = false) {
        glides[s.display]?.cancel(); glides[s.display] = nil
        let m = saved(s), level = s.isBuiltIn ? min(max(level, 0), 1) : m.within(level)
        put(level, on: s.display)
        if showsBar { bar.show("sun.max.fill", s.name, level, on: s.display) }
        guard !s.isBuiltIn, lit != s.display, frontBrightness == nil, !isTuning else { return }
        activePreset = nil
        if settings.automatic == .follow, let macLevel {
            remember(s) { var match = $0.match ?? .guess; match.set(.init(mac: macLevel, monitor: level)); $0.match = match; $0.levels.brightness = level }
            sync = .changedByYou
        } else { remember(s) { $0.levels.brightness = level } }
    }
    /// One control for every display, each within its own limits.
    var together: Double {
        get { adjustable.first { !$0.isBuiltIn }.map { s in let m = saved(s); return ((s.levels.brightness ?? 0) - m.lowest) / (m.highest - m.lowest) } ?? 0 }
        set { for s in adjustable { let m = saved(s); setBrightness(s.isBuiltIn ? newValue : m.lowest + newValue * (m.highest - m.lowest), s) } }
    }

    func setContrast(_ level: Double, _ s: Screen, showsBar: Bool = false) {
        send(.contrast, level, s); activePreset = nil
        remember(s) { $0.levels.contrast = level }
        if showsBar { bar.show("circle.lefthalf.filled", s.name, level, on: s.display) }
    }
    func setVolume(_ level: Double, _ s: Screen, showsBar: Bool = false) {
        if s.isMuted { setMuted(false, s) }
        send(.volume, level, s)
        remember(s) { $0.levels.volume = level }
        if showsBar { bar.show(LevelBar.speaker(level, false), s.name, level, on: s.display) }
    }
    func setMuted(_ on: Bool, _ s: Screen, showsBar: Bool = false) {
        guard s.values[.mute] != nil else {
            // Some monitors only have a volume.
            if on { send(.volume, 0, s); update(s.display) { $0.levels.volume = s.levels.volume } } else { send(.volume, s.levels.volume ?? 0.3, s) }
            update(s.display) { $0.isMuted = on }
            if showsBar { bar.show(LevelBar.speaker(s.levels.volume ?? 0, on), s.name, on ? nil : s.levels.volume ?? 0, on: s.display) }
            return
        }
        links[s.display]?.change(.mute, to: on ? 1 : 2)
        update(s.display) { $0.isMuted = on }
        if showsBar { bar.show(LevelBar.speaker(s.levels.volume ?? 0, on), s.name, on ? nil : s.levels.volume ?? 0, on: s.display) }
    }
    func setDimming(_ amount: Double, _ s: Screen) {
        remember(s) { $0.levels.dimming = amount > 0.005 ? min(amount, Dimming.most) : nil }
        dim(s)
    }
    func setLimits(_ s: Screen, _ change: (inout MonitorSettings) -> Void) {
        remember(s, change)
        if let b = screen(s.display)?.levels.brightness, saved(s).within(b) != b { setBrightness(saved(s).within(b), s) }
    }
    private func send(_ c: DDC.Control, _ level: Double, _ s: Screen) {
        guard let v = s.values[c] else { return }
        let raw = v.raw(level)
        changedAt[s.display] = Date()
        update(s.display) {
            $0.values[c]?.now = raw
            if c == .contrast { $0.levels.contrast = level } else if c == .volume { $0.levels.volume = level }
        }
        if raw != v.now { links[s.display]?.change(c, to: raw) }
    }

    // MARK: Colours

    func colours(_ s: Screen) -> WhiteTint.Colours? {
        guard let s = screen(s.display), let r = s.values[.red], let g = s.values[.green], let b = s.values[.blue] else { return nil }
        return .init(red: r.now, green: g.now, blue: b.now)
    }
    func setColours(_ c: WhiteTint.Colours, _ s: Screen, saving: Bool = true) {
        for (control, v) in [(DDC.Control.red, c.red), (.green, c.green), (.blue, c.blue)] { setRaw(control, v, s) }
        if saving { remember(s) { $0.colours = c } }
    }
    func setRaw(_ c: DDC.Control, _ v: Int, _ s: Screen) {
        guard let now = screen(s.display)?.values[c], now.now != v else { return }
        links[s.display]?.change(c, to: v)
        changedAt[s.display] = Date()
        update(s.display) { $0.values[c]?.now = v; if c == .contrast { $0.levels.contrast = $0.values[c]?.level }; if c == .brightness { $0.levels.brightness = $0.values[c]?.level } }
    }
    func setColourPreset(_ code: Int, _ s: Screen) {
        setRaw(.colourPreset, code, s)
        remember(s) { $0.colours = nil }
        // The monitor picks new colour levels, so ask for them.
        look(.glance, after: 1)
    }
    /// nil goes back to the profile it had before Scurry changed it.
    @discardableResult func useProfile(_ path: String?, _ s: Screen) -> Bool {
        let m = saved(s)
        guard let path else {
            guard m.profile != nil else { return true }
            guard ColourProfiles.use(m.ownProfile, on: s.display) || ColourProfiles.use(nil, on: s.display) else { return false }
            remember(s) { $0.profile = nil; $0.ownProfile = nil }
            return true
        }
        let own = m.profile == nil ? ColourProfiles.chosen(on: s.display) : m.ownProfile
        guard ColourProfiles.use(path, on: s.display) else { return false }
        remember(s) { $0.profile = path; $0.ownProfile = own }
        return true
    }
    /// Everything as it was when Scurry first saw this monitor.
    func restoreOriginal(_ s: Screen) {
        let m = saved(s)
        // The preset last, because changing a colour can switch it.
        for c in [DDC.Control.brightness, .contrast, .red, .green, .blue, .colourPreset] { if let v = m.original?[Int(c.rawValue)] { links[s.display]?.change(c, to: v); update(s.display) { $0.values[c]?.now = v } } }
        useProfile(nil, s)
        update(s.display) { $0.levels.brightness = $0.values[.brightness]?.level ?? 1; $0.levels.contrast = $0.values[.contrast]?.level }
        remember(s) { $0.colours = nil; $0.match = nil; $0.levels = DisplayLevels(volume: $0.levels.volume) }
        if settings.automatic != .off { settings.automatic = .off }
        activePreset = nil
        if let s = screen(s.display) { dim(s) }
    }
    /// For removing Scurry: gives back whatever tuning changed, before its data goes.
    func restoreTuned() {
        for s in monitors where saved(s).colours != nil || saved(s).profile != nil {
            let m = saved(s)
            links[s.display]?.finish([DDC.Control.contrast, .red, .green, .blue, .colourPreset].compactMap { c in m.original?[Int(c.rawValue)].map { (c, $0) } })
            useProfile(nil, s)
        }
    }

    // MARK: Automatic

    private func refreshTimer() {
        let every: Double? = !isActive ? nil : settings.automatic == .follow ? 1 : settings.automatic == .schedule ? 20 : nil
        guard timer?.timeInterval != every || (every != nil && timer?.isValid != true) else { return }
        timer?.invalidate(); timer = nil
        if every == nil || settings.automatic != .follow { macLevel = nil }
        guard let every else { refreshSync(); return }
        let t = Timer(timeInterval: every, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = every / 5
        RunLoop.main.add(t, forMode: .common); timer = t
        tick()
    }
    private func tick() {
        guard isActive, !isTuning, !screens.isEmpty else { return }
        guard settings.automatic == .follow else { runSchedule(); return }
        let now = builtIn.flatMap { HiddenFunctions.brightness($0.display) }
        guard let now else {
            // With the lid closed there's nothing to follow. The last level stays.
            if sync != .paused { refreshSync() }
            return
        }
        // Tiny changes would only make the monitor flicker.
        if let macLevel, abs(now - macLevel) < 0.01 { return }
        let isFirst = macLevel == nil
        macLevel = now
        if let b = builtIn { update(b.display) { $0.levels.brightness = now } }
        if sync == .changedByYou, !isFirst { sync = .inSync }
        settle()
    }
    private func refreshSync() {
        let new: SyncState = !isActive || settings.automatic != .follow ? .off
            : !monitors.contains { $0.levels.brightness != nil } ? .nothingToControl
            : builtIn.flatMap { HiddenFunctions.brightness($0.display) } == nil ? .paused
            : sync == .changedByYou ? .changedByYou : .inSync
        if sync != new { sync = new }
    }

    /// Today's sun where this time zone's main city is.
    static func sun(_ date: Date = Date()) -> Sun {
        let zone = TimeZone.current
        guard let table = try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8), let p = Sun.place(of: zone.identifier, in: table),
              let day = Calendar.current.ordinality(of: .day, in: .year, for: date) else { return .typical }
        return Sun(latitude: p.latitude, longitude: p.longitude, day: day, offsetMinutes: zone.secondsFromGMT(for: date) / 60) ?? .typical
    }
    private func runSchedule() {
        let now = Date(), c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let minute = c.hour! * 60 + c.minute!, sun = Self.sun(now)
        guard let moment = DisplayMoment.current(settings.moments, at: minute, sun: sun), let p = settings.presets.first(where: { $0.id == moment.preset }) else { return }
        // Each moment acts once, so a level changed by hand stays until the next one.
        let mark = moment.mark(at: now, sun: sun)
        guard UserDefaults.standard.string(forKey: "displayMoment") != mark, !monitors.isEmpty else { return }
        UserDefaults.standard.set(mark, forKey: "displayMoment")
        use(p, byHand: false)
    }

    // MARK: Presets

    func use(_ p: DisplayPreset, byHand: Bool = true) {
        // Following the MacBook would undo it a moment later.
        if byHand, settings.automatic == .follow { settings.automatic = .off }
        for s in monitors {
            let l = p.levels(for: s.monitor)
            remember(s) { $0.levels.brightness = l.brightness ?? $0.levels.brightness; $0.levels.dimming = l.dimming }
            if let c = l.contrast { send(.contrast, c, s); remember(s) { $0.levels.contrast = c } }
            dim(s)
        }
        settle()
        activePreset = p.id
    }
    /// Keeps the levels of now.
    func keep(in id: String) {
        guard let i = settings.presets.firstIndex(where: { $0.id == id }) else { return }
        for s in monitors { settings.presets[i].keep(DisplayLevels(brightness: s.levels.brightness, contrast: s.levels.contrast, dimming: saved(s).levels.dimming), for: s.monitor) }
        activePreset = id
    }

    /// The app in front can have a brightness of its own.
    func lookAtApp() {
        let new = isActive ? model.frontBrightness : nil
        guard new != frontBrightness else { return }
        if new != nil { keepLevels() }
        frontBrightness = new
        settle()
    }

    /// Before borrowing a display's brightness for a while, so there's something to go back to.
    private func keepLevels() {
        guard frontBrightness == nil, lit == nil else { return }
        for s in monitors where saved(s).levels.brightness == nil { remember(s) { $0.levels.brightness = s.levels.brightness } }
    }

    // MARK: Blackout, face light and rescue

    func toggleBlackout(_ d: CGDirectDisplayID) {
        if covers.has(.black, d) { covers.hide(.black, d); black = Set(covers.displays(.black)); return }
        guard isActive, let here = NSScreen.showing(d)?.display else { return }
        guard NSScreen.screens.contains(where: { $0.display != here && !black.contains($0.display ?? 0) }) else {
            model.message = screens.count > 1 ? L("Your displays show the same picture, so blacking one out would leave you with nothing to see. Turn off mirroring in System Settings > Displays first.") : L("This is the only display in use, so Scurry won't black it out.")
            return
        }
        if !settings.hasSeenBlackout {
            let a = NSAlert()
            a.messageText = L("Black out \(screen(d)?.name ?? "this display")?")
            a.informativeText = L("To bring it back, click the black screen. To bring every display back from anywhere, press \(RescueKey.title).")
            a.addButton(withTitle: L("Black Out")); a.addButton(withTitle: L("Cancel"))
            NSApp.activate()
            guard a.runModal() == .alertFirstButtonReturn else { return }
            settings.hasSeenBlackout = true
        }
        covers.black(here); black = Set(covers.displays(.black))
    }
    func toggleFaceLight(_ d: CGDirectDisplayID) {
        keepLevels()
        let old = lit
        if let old { covers.hide(.light, old); lit = nil }
        if old != d, isActive, let here = NSScreen.showing(d)?.display { covers.light(here, warmth: settings.faceLightWarmth); lit = covers.has(.light, here) ? d : nil }
        for s in screens { dim(s) }
        settle()
    }
    func setWarmth(_ w: Double) {
        settings.faceLightWarmth = w
        if let lit, let here = NSScreen.showing(lit)?.display { covers.light(here, warmth: w) }
    }
    private func clearCovers() {
        for d in covers.displays(.black) { covers.hide(.black, d) }
        for d in covers.displays(.light) { covers.hide(.light, d) }
        black = []; lit = nil
    }
    /// Makes every screen easy to see again, whatever was done to it.
    func rescue() {
        clearCovers()
        reconnectAll()
        if settings.extraBrightness != nil { settings.extraBrightness = nil }
        frontBrightness = nil
        if settings.automatic != .off { settings.automatic = .off }
        for s in monitors {
            remember(s) { $0.levels.dimming = nil; $0.levels.brightness = max($0.levels.brightness ?? 0, 0.7, $0.lowest) }
            put(saved(s).within(max(s.levels.brightness ?? 0, 0.7)), on: s.display)
            if let c = s.levels.contrast, c < 0.3 { setContrast(0.6, s) }
            dim(s)
        }
        if let b = builtIn, (b.levels.brightness ?? 1) < 0.5 { put(0.6, on: b.display) }
    }

    // MARK: Input, resolution and places

    func switchInput(_ i: DisplayInput, _ s: Screen) {
        guard s.values[.input] != nil else { return }
        let code = saved(s).code(i)
        guard screen(s.display)?.values[.input]?.now != code else { return }
        let a = NSAlert()
        a.messageText = L("Switch \(s.name) to \(i.title)?")
        a.informativeText = L("This Mac's picture will leave that monitor. To come back, use the monitor's own buttons. Some monitors also let you switch back from here.")
        a.addButton(withTitle: L("Switch")); a.addButton(withTitle: L("Cancel"))
        NSApp.activate()
        guard a.runModal() == .alertFirstButtonReturn else { return }
        setRaw(.input, code, s)
    }
    func restart(_ s: Screen) {
        Task { if await !DisplayMode.restart(s.display) { model.message = L("\(s.name) offers only one mode, so Scurry can't restart its picture. Unplug its cable and plug it in again.") } }
    }
    func setMode(_ m: DisplayMode, _ s: Screen) {
        NSApp.activate()
        if !DisplayMode.tryOut(m, on: s.display, name: s.name) { model.message = L("macOS didn't accept that resolution.") }
        objectWillChange.send()
    }

    private var layout: [DisplaySpot] {
        screens.map { s in let b = CGDisplayBounds(s.display); return DisplaySpot(monitor: s.monitor, x: Int(b.minX), y: Int(b.minY)) }
    }
    func keepLayout() {
        guard screens.count > 1, !screens.contains(where: \.isMirrored) else { return }
        var d = settings; d.keep(layout); if d != settings { settings = d }
    }
    private func restoreLayout() {
        guard screens.count > 1, !screens.contains(where: \.isMirrored) else { return }
        guard let old = settings.layout(for: Set(screens.map(\.monitor))) else { keepLayout(); return }
        guard Set(old) != Set(layout), old.contains(where: { $0.x == 0 && $0.y == 0 }) else { return }
        let places = screens.compactMap { s in old.first { $0.monitor == s.monitor }.map { (s.display, $0) } }
        DisplayMode.configure(true) { c in places.allSatisfy { CGConfigureDisplayOrigin(c, sharp[$0]?.id ?? $0, Int32(clamping: $1.x), Int32(clamping: $1.y)) == .success } }
    }

    // MARK: Keys and mouse

    func otherAppsChanged(_ apps: [String]) { if otherApps != apps { otherApps = apps; refreshAsked() } }
    private func speakerChanged() { speaker = Speaker.current(); refreshAsked() }

    /// Sound leaves through this monitor, and macOS has no volume for it.
    private var speaking: Screen? {
        guard let speaker, speaker.isMonitor, !speaker.macOSCanChangeIt else { return nil }
        let able = monitors.filter { $0.levels.volume != nil }
        return able.first { $0.name == speaker.name } ?? (able.count == 1 ? able.first : nil)
    }
    private func refreshAsked() {
        var a = Asked()
        a.isOn = isActive
        a.targets.target = settings.target
        a.step = settings.stepPercent; a.macHasVolume = speaker?.macOSCanChangeIt == true
        a.targets.spots = adjustable.map { .init(id: $0.monitor, frame: CGDisplayBounds(NSScreen.showing($0.display)?.display ?? $0.display), isBuiltIn: $0.isBuiltIn, isChosen: $0.isBuiltIn ? false : saved($0).isChosen) }
        a.targets.speaker = speaking?.monitor
        a.takesKeys = isActive && settings.usesKeys && otherApps.isEmpty && !monitors.isEmpty
        let takesKeys = a.takesKeys
        asked.withLock { [a] in $0 = a }
        if takesKeys && model.hasPermission { keys?.start() } else { keys?.stop() }
        rescueKey?.set(isActive && (!monitors.isEmpty || !off.isEmpty || settings.extraBrightness != nil))
    }

    /// From a mouse button or the wheel. Returns false if macOS should do it instead. Any thread.
    nonisolated func handle(_ action: SystemAction) -> Bool {
        let a = asked.withLock { $0 }, point = CGEvent(source: nil)?.location ?? .zero
        switch action {
        case .brightnessUp, .brightnessDown: return change(action == .brightnessUp, a.step, a.isOn ? a.targets.screens(at: point) : [])
        case .volumeUp, .volumeDown, .mute: 
            let up = action == .mute ? nil : action == .volumeUp
            if sound(up, a.step, a.isOn ? a.targets.speaker : nil) { return true }
            guard let c = Speaker.change(up: up, percent: a.step) else { return false }
            showSound(c); return true
        case .contrastUp, .contrastDown, .nextInput, .nextPreset, .blackout, .faceLight, .displayOff, .displaysOn, .extraBright:
            if a.isOn { Task { @MainActor in self.perform(action) } }
            return true
        default: return false
        }
    }
    private nonisolated func pressed(_ key: MediaKeys.Key, _ isFine: Bool) -> Bool {
        let a = asked.withLock { $0 }, step = isFine ? 1 : a.step
        guard a.takesKeys else { return false }
        switch key {
        case .brightnessUp, .brightnessDown: return change(key == .brightnessUp, step, a.targets.screens(at: CGEvent(source: nil)?.location ?? .zero))
        case .volumeUp, .volumeDown, .mute: 
            let up = key == .mute ? nil : key == .volumeUp
            if sound(up, step, a.targets.speaker) { return true }
            guard a.macHasVolume else { return false }
            Self.soundQueue.async { if let c = Speaker.change(up: up, percent: step) { self.showSound(c) } }
            return true
        }
    }
    private nonisolated static let soundQueue = DispatchQueue(label: "Scurry sound", qos: .userInteractive)
    private nonisolated func showSound(_ c: Speaker.Change) {
        Task { @MainActor in
            guard let d = NSScreen.underPointer?.display ?? NSScreen.main?.display else { return }
            self.bar.show(LevelBar.speaker(c.level, c.isMuted), c.name, c.isMuted ? nil : c.level, on: d)
        }
    }
    private nonisolated func change(_ up: Bool, _ percent: Int, _ ids: [MonitorID]) -> Bool {
        guard !ids.isEmpty else { return false }
        Task { @MainActor in
            for s in self.adjustable where ids.contains(s.monitor) { self.setBrightness(LevelStep.next(s.levels.brightness ?? 0, up: up, percent: percent), s, showsBar: true) }
        }
        return true
    }
    private nonisolated func sound(_ up: Bool?, _ percent: Int, _ id: MonitorID?) -> Bool {
        guard let id else { return false }
        Task { @MainActor in
            guard let s = self.monitors.first(where: { $0.monitor == id }) else { return }
            if let up { self.setVolume(LevelStep.next(s.levels.volume ?? 0, up: up, percent: percent), s, showsBar: true) } else { self.setMuted(!s.isMuted, s, showsBar: true) }
        }
        return true
    }
    /// Several steps at once, for a finger sliding along the trackpad.
    func slideBrightness(_ steps: Int, percent: Int) {
        func moved(_ v: Double) -> Double { (0..<abs(steps)).reduce(v) { l, _ in LevelStep.next(l, up: steps > 0, percent: percent) } }
        let point = CGEvent(source: nil)?.location ?? .zero, ids = isActive ? asked.withLock { $0.targets }.screens(at: point) : []
        let some = adjustable.filter { ids.contains($0.monitor) }
        for s in some { setBrightness(moved(s.levels.brightness ?? 0), s, showsBar: true) }
        // The MacBook's own screen, and others that macOS looks after.
        guard some.isEmpty, let d = NSScreen.underPointer?.display, let now = HiddenFunctions.brightness(d) else { return }
        let new = moved(now)
        HiddenFunctions.setBrightness(d, new)
        update(d) { $0.levels.brightness = new }
        bar.show("sun.max.fill", screen(d)?.name ?? NSScreen.underPointer?.localizedName ?? "", new, on: d)
    }
    func slideVolume(_ steps: Int, percent: Int) {
        let a = asked.withLock { $0 }
        if isActive, let id = a.targets.speaker, let s = monitors.first(where: { $0.monitor == id }) {
            setVolume((0..<abs(steps)).reduce(s.levels.volume ?? 0) { l, _ in LevelStep.next(l, up: steps > 0, percent: percent) }, s, showsBar: true); return
        }
        Self.soundQueue.async {
            var last: Speaker.Change?
            for _ in 0..<abs(steps) { last = Speaker.change(up: steps > 0, percent: percent) ?? last }
            if let last { self.showSound(last) }
        }
    }
    func slideKeyboardLight(_ steps: Int, percent: Int) {
        guard let now = KeyboardLight.level, let d = NSScreen.underPointer?.display else { return }
        let new = (0..<abs(steps)).reduce(now) { l, _ in LevelStep.next(l, up: steps > 0, percent: percent) }
        KeyboardLight.level = new
        bar.show("light.max", L("Keyboard light"), new, on: d)
    }
    /// The display under the pointer. A mirrored or only monitor counts from anywhere.
    private var pointed: Screen? {
        let here = NSScreen.underPointer?.display
        return monitors.first { NSScreen.showing($0.display)?.display == here } ?? (monitors.count == 1 ? monitors.first : nil)
    }
    private func perform(_ action: SystemAction) {
        switch action {
        case .contrastUp, .contrastDown:
            if let s = pointed, let c = s.levels.contrast { setContrast(LevelStep.next(c, up: action == .contrastUp, percent: settings.stepPercent), s, showsBar: true) }
        case .nextPreset: if let p = settings.preset(after: activePreset) { use(p); for s in monitors { bar.show("slider.horizontal.3", p.title, p.levels(for: s.monitor).brightness ?? 0, on: s.display) } }
        case .nextInput: if let s = pointed, let now = s.values[.input]?.now, let next = saved(s).input(after: now) { switchInput(next, s) }
        case .blackout: if let d = NSScreen.underPointer?.display { toggleBlackout(d) }
        case .faceLight: if let d = lit ?? pointed?.display ?? NSScreen.underPointer?.display { toggleFaceLight(d) }
        case .displayOff: if let here = NSScreen.underPointer?.display { disconnect(screens.first { NSScreen.showing($0.display)?.display == here }?.display ?? here) }
        case .displaysOn: reconnectAll()
        case .extraBright: if ExtraLightController.isPossible { settings.extraBrightness = settings.extraBrightness == nil ? 1.4 : nil }
        default: break
        }
    }

    // MARK: Disconnecting

    /// The displays someone could turn off now.
    func canDisconnect(_ d: CGDirectDisplayID) -> Bool {
        guard DisplaySwitch.isPossible, isActive, screen(d)?.isMirrored != true else { return false }
        return DisplaysOff.canTurnOff(d, on: Self.online().subtracting(black))
    }
    func disconnect(_ d: CGDirectDisplayID) {
        let name = screen(d)?.name ?? L("this display")
        guard canDisconnect(d) else { model.message = L("\(name) is the only display you can see now, so Scurry won't disconnect it."); return }
        setSharp(nil, on: d)
        off[d] = name; saveOff()
        guard DisplaySwitch.set(d, on: false) else { off[d] = nil; saveOff(); model.message = L("macOS didn't let Scurry disconnect \(name)."); return }
        refreshAsked()
        if !settings.hasSeenDisplayOff {
            guard DisplayMode.keeps(L("Keep \(name) disconnected?\n\nTo bring it back at any time, use the Displays page or press \(RescueKey.title).")) else { reconnect(d); return }
            settings.hasSeenDisplayOff = true
        }
    }
    func reconnect(_ d: CGDirectDisplayID) {
        guard off[d] != nil else { return }
        DisplaySwitch.set(d, on: true)
        off[d] = nil; saveOff(); refreshAsked()
    }
    func reconnectAll() { for d in off.keys.sorted() { reconnect(d) } }
    private func saveOff() {
        UserDefaults.standard.set(off.keys.map { Int($0) }, forKey: "displaysOff")
        DisplaySwitch.guardAgainstCrash(off.keys.sorted())
    }
    /// From last time, if Scurry and its helper both ended suddenly.
    private func bringBackLeftOver() {
        for d in UserDefaults.standard.array(forKey: "displaysOff") as? [Int] ?? [] { if let d = UInt32(exactly: d) { DisplaySwitch.set(d, on: true) } }
        UserDefaults.standard.removeObject(forKey: "displaysOff")
    }

    // MARK: Sharp sizes

    func sharpChoices(_ s: Screen) -> [SharpSize] {
        guard VirtualScreen.isPossible, !s.isBuiltIn, !s.isMirrored else { return [] }
        let native = DisplayMode.all(s.display).filter(\.isNative).max { $0.mode.pixelWidth < $1.mode.pixelWidth }?.mode
        // While a monitor copies a sharp picture, its own list is different, so remember what it was.
        if sharp[s.display] == nil, let native { pixels[s.display] = (native.pixelWidth, native.pixelHeight) }
        return pixels[s.display].map { SharpSize.choices(pixelWidth: $0.0, pixelHeight: $0.1) } ?? []
    }
    private var pixels: [CGDirectDisplayID: (Int, Int)] = [:]
    /// Someone chose a size. Goes back by itself unless they say it's fine.
    func chooseSharp(_ size: SharpSize?, _ s: Screen) {
        let old = saved(s).sharp
        guard size != old || (size != nil) != (sharp[s.display] != nil) else { return }
        guard setSharp(size, on: s.display) else { model.message = L("macOS didn't make a sharp picture for \(s.name)."); return }
        if size != nil, !DisplayMode.keeps(L("Keep this size on \(s.name)?")) { setSharp(old, on: s.display); return }
        remember(s) { $0.sharp = size }
    }
    @discardableResult private func setSharp(_ size: SharpSize?, on d: CGDirectDisplayID) -> Bool {
        let old = sharp[d]
        guard let size else {
            guard old != nil else { return true }
            DisplayMode.configure(false) { CGConfigureDisplayMirrorOfDisplay($0, d, kCGNullDirectDisplay) == .success }
            sharp[d] = nil
            return true
        }
        guard let s = screen(d), !s.isMirrored else { return false }
        let hertz = DisplayMode.current(d)?.mode.refreshRate ?? 0, place = CGDisplayBounds(d), isMain = CGDisplayIsMain(d) != 0 || (old.map { CGDisplayIsMain($0.id) != 0 } ?? false)
        // If this ever brings Scurry down, it isn't tried again by itself.
        UserDefaults.standard.set(true, forKey: "sharpTrying")
        defer { Task { try? await Task.sleep(for: .seconds(6)); UserDefaults.standard.removeObject(forKey: "sharpTrying") } }
        guard let new = VirtualScreen(name: s.name, width: size.width, height: size.height, hertz: hertz > 1 ? hertz : 60, millimetres: CGDisplayScreenSize(d), serial: d &+ 1) else { return false }
        let done = DisplayMode.configure(false) { c in
            CGConfigureDisplayMirrorOfDisplay(c, d, new.id) == .success && (isMain || CGConfigureDisplayOrigin(c, new.id, Int32(clamping: Int(place.minX)), Int32(clamping: Int(place.minY))) == .success)
        }
        if done { sharp[d] = new }
        return done
    }
    private func restoreSharp() {
        if UserDefaults.standard.bool(forKey: "sharpTrying") {
            for s in monitors where saved(s).sharp != nil && sharp[s.display] == nil { remember(s) { $0.sharp = nil } }
            UserDefaults.standard.removeObject(forKey: "sharpTrying"); return
        }
        for s in monitors where sharp[s.display] == nil && off[s.display] == nil { if let size = saved(s).sharp { _ = sharpChoices(s); setSharp(size, on: s.display) } }
    }
    private func removeSharp() { for d in Array(sharp.keys) { setSharp(nil, on: d) } }

    // MARK: Links

    /// The displays a link means: one by name, or the one under the pointer.
    private func meant(_ name: String?) -> [Screen] {
        guard let name else { return [pointed ?? monitors.first].compactMap { $0 } }
        if name.lowercased() == "all" { return monitors }
        return LinkCommand.match(name, in: screens.map(\.name)).map { [screens[$0]] } ?? []
    }
    /// Returns why not, or nil.
    func follow(_ c: LinkCommand) -> String? {
        guard isActive else { return L("Scurry isn't controlling displays just now.") }
        let none = L("No connected display matches that link.")
        func new(_ now: Double?, _ a: LinkCommand.Amount) -> Double { switch a { case .to(let v): min(max(v, 0), 1); case .by(let v): min(max((now ?? 0) + v, 0), 1) } }
        switch c {
        case .level(.volume, let amount, nil) where speaking == nil:
            guard Speaker.set({ new($0, amount) }) else { return L("The volume can't be changed from here.") }
        case .level(let level, let amount, let name):
            let all = level == .volume && name == nil ? [speaking].compactMap { $0 } : meant(name)
            guard !all.isEmpty else { return none }
            for s in all {
                switch level {
                case .brightness: setBrightness(new(s.levels.brightness, amount), s, showsBar: true)
                case .contrast: if s.levels.contrast != nil { setContrast(new(s.levels.contrast, amount), s, showsBar: true) }
                case .volume: if s.levels.volume != nil { setVolume(new(s.levels.volume, amount), s, showsBar: true) }
                }
            }
        case .preset(let name):
            guard let p = settings.presets.first(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame || $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame || $0.id == name.lowercased() }) else { return L("There's no preset called “\(name)”.") }
            use(p)
        case .input(let i, let name):
            guard let s = meant(name).first else { return none }
            switchInput(i, s)
        case .follow(let on): settings.automatic = on ?? (settings.automatic != .follow) ? .follow : .off
        case .blackout(let name): guard let s = meant(name).first else { return none }; toggleBlackout(s.display)
        case .faceLight(let name): guard let s = meant(name).first else { return none }; toggleFaceLight(s.display)
        case .rescue: rescue()
        case .pause: break
        }
        return nil
    }

    // MARK: Tuning

    /// Direct control for the tuning steps, without saving or learning anything.
    func tryBrightness(_ level: Double, _ s: Screen) { glides[s.display]?.cancel(); glides[s.display] = nil; put(level, on: s.display) }
    func setMac(_ level: Double) { if let b = builtIn { HiddenFunctions.setBrightness(b.display, level) } }
    var macNow: Double? { builtIn.flatMap { HiddenFunctions.brightness($0.display) } }
}

extension DisplayInput {
    var title: String { switch self { case .displayPort1: "DisplayPort 1"; case .displayPort2: "DisplayPort 2"; case .hdmi1: "HDMI 1"; case .hdmi2: "HDMI 2"; case .usbC: "USB-C" } }
}
