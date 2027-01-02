import CoreGraphics
import Foundation
import ScurryCore
import os

/// Apple's own trackpad software, which isn't documented. Each part is looked up by name, and without them there are no trackpad features.
enum Multitouch {
    typealias Device = UnsafeMutableRawPointer
    typealias Frame = @convention(c) (Device?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
    private static let library = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY)
    private static func find<T>(_ name: String, _ type: T.Type) -> T? { library.flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: type) } }
    static let list = find("MTDeviceCreateList", (@convention(c) () -> Unmanaged<CFArray>?).self)
    static let register = find("MTRegisterContactFrameCallback", (@convention(c) (Device, Frame) -> Void).self)
    static let unregister = find("MTUnregisterContactFrameCallback", (@convention(c) (Device, Frame) -> Void).self)
    static let start = find("MTDeviceStart", (@convention(c) (Device, Int32) -> Int32).self)
    static let stop = find("MTDeviceStop", (@convention(c) (Device) -> Int32).self)
    static let size = find("MTDeviceGetSensorSurfaceDimensions", (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32).self)
    static let id = find("MTDeviceGetDeviceID", (@convention(c) (Device, UnsafeMutablePointer<UInt64>) -> Int32).self)
    static let makeActuator = find("MTActuatorCreateFromDeviceID", (@convention(c) (UInt64) -> Unmanaged<CFTypeRef>?).self)
    static let openActuator = find("MTActuatorOpen", (@convention(c) (CFTypeRef) -> Int32).self)
    static let closeActuator = find("MTActuatorClose", (@convention(c) (CFTypeRef) -> Int32).self)
    static let actuate = find("MTActuatorActuate", (@convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32).self)
    static var isHere: Bool { list != nil && register != nil && unregister != nil && start != nil && stop != nil && size != nil && id != nil }

    /// How macOS 14 to 27 lay out one finger.
    private enum At { static let id = 16, state = 20, x = 32, y = 36, longer = 60, size = 96 }
    static func touches(_ data: UnsafeRawPointer, _ count: Int, width: Double, height: Double) -> [PadTouch] {
        (0..<min(max(count, 0), 20)).compactMap { i in
            let p = data + i * At.size, state = p.loadUnaligned(fromByteOffset: At.state, as: Int32.self)
            // 3 is close, 4 is arriving and 5 is touching. Everything else is on its way out.
            guard (4...5).contains(state) else { return nil }
            func number(_ at: Int) -> Double { Double(p.loadUnaligned(fromByteOffset: at, as: Float.self)) }
            let x = number(At.x), y = number(At.y), longer = number(At.longer)
            guard (-0.1...1.1).contains(x), (-0.1...1.1).contains(y), longer.isFinite else { return nil }
            return PadTouch(id: Int(p.loadUnaligned(fromByteOffset: At.id, as: Int32.self)), x: x * width, y: y * height, length: longer)
        }
    }
}

/// Reads fingers on the trackpad while a trackpad feature is on, and not otherwise. What it reads is used at once and never kept.
/// Everything here happens on the trackpad software's own thread.
final class TouchReader: @unchecked Sendable {
    private struct Pad { var device: Multitouch.Device, id: UInt64, height: Double, width: Double, recognizer: PadRecognizer, actuator: CFTypeRef?, last = 0.0 }
    private struct State { var pads: [Pad] = [], devices: CFArray?, settings = TrackpadSettings(), isBlocked = false, sliding: PadEdge? }
    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    /// On the trackpad's thread.
    var onOutput: (@Sendable (PadRecognizer.Output, _ edgeLength: Double) -> Void)?
    /// The callback can't carry anything, and there's only one reader.
    nonisolated(unsafe) private static weak var current: TouchReader?
    private static let frame: Multitouch.Frame = { device, data, count, _, _ in
        if let device { current?.read(device, data, Int(count)) }
        return 0
    }

    init() { Self.current = self }
    var isReading: Bool { state.withLock { !$0.pads.isEmpty } }
    var hasTicks: Bool { state.withLock { $0.pads.contains { $0.actuator != nil } } }

    /// Starts, stops or changes what to look for. Call from the main thread.
    func set(_ s: TrackpadSettings?, isBlocked: Bool) {
        guard let s, s.isNeeded, Multitouch.isHere else { stop(); return }
        state.withLock { st in
            st.settings = s; st.isBlocked = isBlocked
            for i in st.pads.indices { st.pads[i].recognizer.settings = s }
        }
        if isBlocked { cancel() }
        if !isReading { begin() }
    }

    /// The trackpads connected now, to see whether anything changed.
    static func connected() -> Set<UInt64> { Set(pads(Multitouch.list?()?.takeRetainedValue()).map(\.id)) }
    private static func pads(_ list: CFArray?) -> [(device: Multitouch.Device, id: UInt64, width: Double, height: Double)] {
        guard let list, let size = Multitouch.size, let number = Multitouch.id else { return [] }
        return (0..<CFArrayGetCount(list)).compactMap { i in
            guard let d = CFArrayGetValueAtIndex(list, i).map({ UnsafeMutableRawPointer(mutating: $0) }) else { return nil }
            var w: Int32 = 0, h: Int32 = 0, id: UInt64 = 0
            guard size(d, &w, &h) == 0, number(d, &id) == 0 else { return nil }
            // In hundredths of a millimetre. A Magic Mouse is taller than it's wide, and not for sliding on.
            guard w > h, w >= 8000, h >= 4000 else { return nil }
            return (d, id, Double(w) / 100, Double(h) / 100)
        }
    }

    private func begin() {
        guard let list = Multitouch.list?()?.takeRetainedValue() else { return }
        let found = Self.pads(list), settings = state.withLock { $0.settings }
        let pads = found.map { p -> Pad in
            var a: CFTypeRef?
            if settings.ticks, let made = Multitouch.makeActuator?(p.id)?.takeRetainedValue(), Multitouch.openActuator?(made) == 0 { a = made }
            return Pad(device: p.device, id: p.id, height: p.height, width: p.width, recognizer: PadRecognizer(settings: settings, width: p.width, height: p.height), actuator: a)
        }
        state.withLockUnchecked { $0.pads = pads; $0.devices = list }
        for p in pads { Multitouch.register?(p.device, Self.frame); _ = Multitouch.start?(p.device, 0) }
    }
    func stop() {
        cancel()
        let (pads, list) = state.withLockUnchecked { s in defer { s.pads = []; s.devices = nil }; return (s.pads, s.devices) }
        for p in pads { Multitouch.unregister?(p.device, Self.frame); _ = Multitouch.stop?(p.device); if let a = p.actuator { _ = Multitouch.closeActuator?(a) } }
        // The list owns the devices, so it has to live until here.
        withExtendedLifetime(list) {}
    }
    private func cancel() {
        let out = state.withLockUnchecked { s in s.pads.indices.flatMap { i in s.pads[i].recognizer.cancel().map { ($0, 0.0) } } }
        for (o, l) in out { onOutput?(o, l) }
    }

    private func read(_ device: Multitouch.Device, _ data: UnsafeRawPointer?, _ count: Int) {
        let now = ProcessInfo.processInfo.systemUptime
        let out = state.withLockUnchecked { s -> [(PadRecognizer.Output, Double)] in
            guard !s.isBlocked, let i = s.pads.firstIndex(where: { $0.device == device }) else { return [] }
            let w = s.pads[i].width, h = s.pads[i].height
            let touches = data.map { Multitouch.touches($0, count, width: w, height: h) } ?? []
            s.pads[i].last = now
            // Only how long ago a key was pressed, never which.
            let typed = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
            let keys = ModifierSet(flags: CGEventSource.flagsState(.hidSystemState).rawValue)
            return s.pads[i].recognizer.frame(touches, .init(time: now, keys: keys, sinceTyping: typed)).map { o in
                switch o {
                case .slid(.top, _), .slid(.bottom, _): (o, w)
                default: (o, h)
                }
            }
        }
        for (o, l) in out { onOutput?(o, l) }
    }

    /// A small tick under the finger.
    func tick() {
        let all = state.withLockUnchecked { s in s.pads.filter(\.recognizer.isSliding).compactMap(\.actuator) }
        for a in all { _ = Multitouch.actuate?(a, 3, 0, 0, 0) }
    }
    /// A finger that stopped being reported, for example because the trackpad was turned off.
    var isStale: Bool { state.withLock { s in s.pads.contains { $0.recognizer.isSliding && ProcessInfo.processInfo.systemUptime - $0.last > 0.6 } } }
    func endStale() { cancel() }
}

/// The light behind the MacBook's keys, through the part of macOS that Control Centre uses.
@MainActor enum KeyboardLight {
    private static let client: NSObject? = {
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        return (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
    }()
    private static let ids = NSSelectorFromString("copyKeyboardBacklightIDs"), get = NSSelectorFromString("brightnessForKeyboard:"), put = NSSelectorFromString("setBrightness:forKeyboard:")
    private static var keyboard: UInt64? {
        guard let client, client.responds(to: ids), client.responds(to: get), client.responds(to: put) else { return nil }
        return (client.perform(ids)?.takeRetainedValue() as? [NSNumber])?.first?.uint64Value
    }
    static var level: Double? {
        get {
            guard let client, let keyboard else { return nil }
            typealias Get = @convention(c) (NSObject, Selector, UInt64) -> Float
            return Double(unsafeBitCast(client.method(for: get), to: Get.self)(client, get, keyboard))
        }
        set {
            guard let newValue, let client, let keyboard else { return }
            typealias Put = @convention(c) (NSObject, Selector, Float, UInt64) -> Bool
            _ = unsafeBitCast(client.method(for: put), to: Put.self)(client, put, Float(min(max(newValue, 0), 1)), keyboard)
        }
    }
}
