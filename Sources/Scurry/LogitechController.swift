import AppKit
import IOKit.hid
import ScurryCore
import SwiftUI

/// The gesture button, DPI and thumb wheel on Logitech mice, in the mouse's own language. Nothing is opened until someone
/// turns it on, and the mouse gets everything back when it's turned off, or when Scurry pauses or quits.
@MainActor final class LogitechController: ObservableObject {
    struct Found: Identifiable, Equatable { var id: String, name: String, hasGesture = false, hasThumb = false, speeds: [Int] = [], dpi: Int? }
    enum State: Equatable { case off, looking, ready, nothing, refused }
    @Published private(set) var mice: [Found] = []
    @Published private(set) var state = State.off

    private unowned let model: AppModel
    private let run: (SystemAction) -> Void
    private var manager: IOHIDManager?, links: [LogitechLink] = [], setup: Task<Void, Never>?

    init(model: AppModel, run: @escaping (SystemAction) -> Void) { self.model = model; self.run = run }

    private var settings: LogitechSettings { model.config.logitech }
    static let otherApp = "Logi Options+"
    /// Two apps talking to one mouse would take its buttons from each other.
    var isBusy: Bool { model.otherMouseApps.contains(Self.otherApp) }
    private var isWanted: Bool { settings.isOn && !model.isPaused && model.hasPermission && !isBusy }

    /// Whether a Logitech mouse or receiver is connected at all. This only reads macOS's list.
    static func isConnected() -> Bool {
        let m = IOHIDManagerCreate(nil, 0)
        IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: HIDPP.vendor] as CFDictionary)
        return !((IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>) ?? []).isEmpty
    }

    private var applied: LogitechSettings?
    func settingsChanged() {
        guard isWanted else { if state != .off { stop() }; return }
        if state == .off { start(); return }
        guard applied != settings, state == .ready else { return }
        applied = settings
        let s = settings
        for l in links { l.apply(s) }
        refresh()
    }
    /// A mouse came or went.
    func look() { if state != .off, isWanted { stop(); start() } }
    /// The Mac woke up, and the mouse may have forgotten.
    func woke() { look() }
    func stop() {
        setup?.cancel(); setup = nil
        links.forEach { $0.giveBack() }; links = []
        if let manager { IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue); IOHIDManagerClose(manager, 0) }
        manager = nil; mice = []; state = .off; applied = nil
    }

    private func start() {
        state = .looking
        let m = IOHIDManagerCreate(nil, 0)
        // Logitech's messages travel on pages of their own. The mouse's ordinary movement is never read here.
        IOHIDManagerSetDeviceMatchingMultiple(m, [0xFF43, 0xFF00].map { [kIOHIDVendorIDKey: HIDPP.vendor, kIOHIDDeviceUsagePageKey: $0] } as CFArray)
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        guard IOHIDManagerOpen(m, 0) == kIOReturnSuccess else { state = .refused; return }
        manager = m
        let devices = ((IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>) ?? []).filter { (IOHIDDeviceGetProperty($0, kIOHIDMaxOutputReportSizeKey as CFString) as? Int ?? 0) >= HIDPP.length }
        setup = Task { [weak self] in
            guard let self else { return }
            var found: [LogitechLink] = []
            for d in devices {
                let wire = LogitechWire(d)
                // 255 is the mouse itself over Bluetooth or a cable. 1 to 6 are mice behind a receiver.
                for n: UInt8 in [0xFF, 1, 2, 3, 4, 5, 6] {
                    guard !Task.isCancelled else { return }
                    if let l = await LogitechLink(wire, number: n, onButton: { [weak self] in self?.button($0) }, onMove: { [weak self] in self?.model.engine.move(LogitechSettings.button, dx: $0, dy: $1) }, onThumb: { [weak self] in self?.thumb(up: $0) }) { found.append(l) }
                    if n == 0xFF, !found.isEmpty { break }
                }
            }
            guard !Task.isCancelled else { return }
            links = found; applied = settings
            for l in links { l.apply(settings) }
            state = links.isEmpty ? .nothing : .ready
            refresh()
        }
    }
    private func refresh() { mice = links.enumerated().map { i, l in Found(id: "\(l.name) \(i)", name: l.name, hasGesture: l.gesture != nil, hasThumb: l.hasThumb, speeds: l.speeds, dpi: settings.dpi ?? l.originalDPI) } }

    private func button(_ isDown: Bool) { model.engine.press(LogitechSettings.button, isDown: isDown) }
    private func thumb(up: Bool) { if let a = settings.thumbSet?.actions[up ? .scrollUp : .scrollDown], case .system(let s) = a { run(s) } }

    /// Turning it on gives the gesture button something to do.
    func turn(_ on: Bool) {
        var c = model.config
        c.logitech.isOn = on
        if on, !c.allProfiles.contains(where: { $0.mappings.contains { $0.button == LogitechSettings.button } }) {
            var all: [Trigger: Action?] = DragSet.spaces.actions.mapValues { $0 }
            all[.click] = .system(.missionControl)
            c.defaultProfile.set(all, button: LogitechSettings.button)
        }
        model.config = c
    }
}

/// One device macOS knows, which can be a mouse or a receiver with several.
@MainActor private final class LogitechWire {
    let device: IOHIDDevice
    private let queue = DispatchQueue(label: "Scurry Logitech", qos: .userInitiated)
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var waiting: (message: [UInt8], done: CheckedContinuation<HIDPP.Reply?, Never>, turn: Int)?, turn = 0
    var onNews: [UInt8: (HIDPP.Reply) -> Void] = [:]
    nonisolated(unsafe) private let raw: IOHIDDevice

    init(_ d: IOHIDDevice) {
        device = d; raw = d
        IOHIDDeviceRegisterInputReportCallback(d, buffer, 64, { me, _, _, _, id, bytes, count in
            guard let me, count > 0 else { return }
            var b = Array(UnsafeBufferPointer(start: bytes, count: count))
            // Some versions of macOS leave the report's number out.
            if b[0] != UInt8(truncatingIfNeeded: id) { b.insert(UInt8(truncatingIfNeeded: id), at: 0) }
            let wire = Unmanaged<LogitechWire>.fromOpaque(me).takeUnretainedValue()
            MainActor.assumeIsolated { wire.heard(b) }
        }, Unmanaged.passUnretained(self).toOpaque())
    }
    deinit { IOHIDDeviceRegisterInputReportCallback(raw, buffer, 64, nil, nil); buffer.deallocate() }

    private func heard(_ b: [UInt8]) {
        guard let r = HIDPP.Reply(b) else { return }
        if let w = waiting, r.answers(w.message) { waiting = nil; w.done.resume(returning: r); return }
        if !r.isMine { onNews[r.device]?(r) }
    }
    func send(_ m: [UInt8]) {
        let d = raw
        nonisolated(unsafe) let target = d
        queue.async { _ = IOHIDDeviceSetReport(target, kIOHIDReportTypeOutput, CFIndex(m[0]), m, m.count) }
    }
    /// Sends, and waits a moment for the answer. One at a time.
    func ask(_ m: [UInt8]) async -> HIDPP.Reply? {
        guard waiting == nil else { return nil }
        turn += 1; let mine = turn
        return await withCheckedContinuation { c in
            waiting = (m, c, mine)
            send(m)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in MainActor.assumeIsolated { if let self, let w = self.waiting, w.turn == mine { self.waiting = nil; w.done.resume(returning: nil) } } }
        }
    }
}

/// One mouse: what it has, and what Scurry changed on it.
@MainActor private final class LogitechLink {
    let name: String
    private let wire: LogitechWire, number: UInt8
    private var at: [HIDPP.Feature: UInt8] = [:]
    private(set) var gesture: UInt16?, hasThumb = false, speeds: [Int] = [], originalDPI: Int?
    private var movesToo = false, isDown = false, thumbStep = 10, thumbRest = 0, tookGesture = false, tookThumb = false, changedDPI = false
    private let onButton: (Bool) -> Void, onMove: (Double, Double) -> Void, onThumb: (Bool) -> Void

    init?(_ wire: LogitechWire, number: UInt8, onButton: @escaping (Bool) -> Void, onMove: @escaping (Double, Double) -> Void, onThumb: @escaping (Bool) -> Void) async {
        self.wire = wire; self.number = number; self.onButton = onButton; self.onMove = onMove; self.onThumb = onThumb
        let product = IOHIDDeviceGetProperty(wire.device, kIOHIDProductKey as CFString) as? String ?? "Logitech"
        name = number == 0xFF ? product : "\(product), \(number)"
        guard let hello = await wire.ask(HIDPP.ping(device: number)), !hello.isError else { return nil }
        for f in HIDPP.Feature.allCases { if let r = await wire.ask(HIDPP.find(f, device: number)), !r.isError, let i = r.values.first, i != 0 { at[f] = i } }
        guard !at.isEmpty else { return nil }
        if let f = at[.controls], let n = await wire.ask(HIDPP.message(device: number, feature: f, function: 0)), !n.isError, let count = n.values.first {
            for i in 0..<min(count, 40) {
                guard let c = await wire.ask(HIDPP.control(at: i, feature: f, device: number)), !c.isError, c.values.count >= 9 else { continue }
                let id = UInt16(c.values[0]) << 8 | UInt16(c.values[1])
                // Bit 5 says the button can be sent to software, and the first bit of the last byte that its movement can too.
                if HIDPP.gestureControls.contains(id), c.values[4] & 0x20 != 0 { gesture = id; movesToo = c.values[8] & 1 != 0; break }
            }
        }
        if let f = at[.dpi] {
            if let r = await wire.ask(HIDPP.message(device: number, feature: f, function: 1, [0])), !r.isError { speeds = HIDPP.speeds(r.values) }
            if let r = await wire.ask(HIDPP.message(device: number, feature: f, function: 2, [0])), !r.isError, r.values.count >= 3 { let d = Int(r.values[1]) << 8 | Int(r.values[2]); if d > 0 { originalDPI = d } }
        }
        if let f = at[.thumbWheel] {
            hasThumb = true
            if let r = await wire.ask(HIDPP.message(device: number, feature: f, function: 0)), !r.isError, r.values.count >= 4 { let turn = Int(r.values[2]) << 8 | Int(r.values[3]); if turn > 0 { thumbStep = max(turn / 12, 1) } }
        }
        wire.onNews[number] = { [weak self] in self?.heard($0) }
    }

    private func heard(_ r: HIDPP.Reply) {
        if r.feature == at[.controls], let gesture {
            if r.function == 0 {
                let now = HIDPP.pressed(r.values).contains(gesture)
                if now != isDown { isDown = now; onButton(now) }
            } else if r.function == 1, isDown, let m = HIDPP.movement(r.values) { onMove(Double(m.dx), Double(m.dy)) }
        } else if r.feature == at[.thumbWheel], r.function == 0, tookThumb, let t = HIDPP.turn(r.values) {
            if t * thumbRest < 0 { thumbRest = 0 }
            thumbRest += t
            while abs(thumbRest) >= thumbStep { onThumb(thumbRest > 0); thumbRest -= thumbRest > 0 ? thumbStep : -thumbStep }
        }
    }

    func apply(_ s: LogitechSettings) {
        if let f = at[.controls], let gesture, s.gestureButton || tookGesture { wire.send(HIDPP.divert(gesture, s.gestureButton, moves: movesToo, feature: f, device: number)); tookGesture = s.gestureButton; if !tookGesture { letGo() } }
        if let f = at[.thumbWheel], s.thumbSet != nil || tookThumb { wire.send(HIDPP.divertThumb(s.thumbSet != nil, feature: f, device: number)); tookThumb = s.thumbSet != nil }
        if let f = at[.dpi], let d = s.dpi ?? (changedDPI ? originalDPI : nil), speeds.contains(d) { wire.send(HIDPP.setDPI(d, feature: f, device: number)); changedDPI = s.dpi != nil }
    }
    func giveBack() { var s = LogitechSettings(); s.gestureButton = false; apply(s); letGo(); wire.onNews[number] = nil }
    private func letGo() { if isDown { isDown = false; onButton(false) } }
}

/// On the Pointer page, for people with a Logitech mouse.
struct LogitechCard: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var logitech: LogitechController
    @Local var isHere = false
    var body: some View {
        let s = model.config.logitech
        Group {
            if isHere || s.isOn {
                VStack(alignment: .leading, spacing: 18) {
                    option(L("Logitech extras"), L("The gesture button, DPI and thumb wheel, without another app. Made for MX mice over Bluetooth or a receiver, and new in this version."), Binding(get: { s.isOn }, set: logitech.turn)).toggleStyle(TrailingSwitchStyle())
                    if s.isOn {
                        if logitech.isBusy { Label("Logi Options+ is running, so Scurry leaves the mouse to it. Quit it to use these.", systemImage: "exclamationmark.triangle").fixedSize(horizontal: false, vertical: true) }
                        else if let words = status { Label(words.0, systemImage: words.1).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true) }
                        ForEach(logitech.mice) { m in
                            if m.hasGesture {
                                HStack {
                                    option(L("Use the gesture button"), L("Choose what it does on the Buttons page, under Gesture button."), $model.config.logitech.gestureButton)
                                }.toggleStyle(TrailingSwitchStyle())
                            }
                            if let low = m.speeds.min(), let high = m.speeds.max(), high > low, let now = m.dpi {
                                SliderRow(title: L("Sensor: \(now) DPI"), low: low.formatted(), high: high.formatted(), value: Binding(get: { Double(now) }, set: { v in model.config.logitech.dpi = m.speeds.min { abs(Double($0) - v) < abs(Double($1) - v) } }), range: Double(low)...Double(high), spoken: { "\(Int($0)) DPI" })
                                if s.dpi != nil { Button("Use the mouse's own DPI") { model.config.logitech.dpi = nil }.buttonStyle(PillButtonStyle()) }
                            }
                            if m.hasThumb {
                                HStack {
                                    Text("Thumb wheel")
                                    Spacer(minLength: 12)
                                    Picker("Thumb wheel", selection: Binding(get: { s.thumbSet ?? .off }, set: { model.config.logitech.thumbSet = $0 })) {
                                        Text("Scrolls sideways").tag(WheelSet.off); Text("Volume").tag(WheelSet.volume); Text("Zoom").tag(WheelSet.zoom); Text("Tabs").tag(WheelSet.tabs); Text("Brightness").tag(WheelSet.brightness)
                                    }.labelsHidden().fixedSize().quiet()
                                }
                            }
                        }
                    }
                }.card()
            }
        }.onAppear { isHere = LogitechController.isConnected() }
    }
    private var status: (String, String)? {
        switch logitech.state {
        case .off: model.isPaused ? (L("Scurry is paused."), "pause.circle") : nil
        case .looking: (L("Asking the mouse what it has…"), "magnifyingglass")
        case .nothing: (L("No connected mouse answered with features Scurry knows."), "questionmark.circle")
        case .refused: (L("macOS didn't let Scurry talk to the mouse. Allow Scurry under Input Monitoring in System Settings > Privacy & Security, then turn this off and on."), "hand.raised")
        case .ready: nil
        }
    }
}
