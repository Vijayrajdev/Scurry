import AppKit
import IOKit
import ScurryCore

/// Parts of macOS that Apple doesn't document. Each is looked up by name, so if one is ever missing, Scurry does without it.
enum HiddenFunctions {
    typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    typealias GetLevel = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    typealias SetLevel = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static func find<T>(_ name: String, in library: String, _ type: T.Type) -> T? {
        guard let handle = dlopen(library, RTLD_LAZY), let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
    private static let ioKit = "/System/Library/Frameworks/IOKit.framework/IOKit"
    private static let services = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    static let create = find("IOAVServiceCreateWithService", in: ioKit, Create.self)
    static let write = find("IOAVServiceWriteI2C", in: ioKit, Transfer.self)
    static let read = find("IOAVServiceReadI2C", in: ioKit, Transfer.self)
    private static let getLevel = find("DisplayServicesGetBrightness", in: services, GetLevel.self)
    private static let setLevel = find("DisplayServicesSetBrightness", in: services, SetLevel.self)

    /// The brightness of a display Apple made, from 0 to 1.
    static func brightness(_ d: CGDirectDisplayID) -> Double? {
        var v: Float = -1
        guard let getLevel, getLevel(d, &v) == 0, (0...1).contains(v) else { return nil }
        return Double(v)
    }
    static func setBrightness(_ d: CGDirectDisplayID, _ v: Double) { _ = setLevel?(d, Float(min(max(v, 0), 1))) }
}

/// The cable to one monitor. Monitors answer slowly, so everything happens on a queue of its own, never on the mouse's thread.
final class MonitorLink: @unchecked Sendable {
    private let service: CFTypeRef
    private let queue = DispatchQueue(label: "Scurry monitor", qos: .userInitiated)
    private var changes = ChangeQueue(), isWaiting = false, isClosed = false
    /// Changes the monitor hasn't been asked about yet, and how often each was sent again.
    private var unproven: [DDC.Control: (value: Int, again: Int)] = [:], proof: DispatchWorkItem?
    /// Not the input or the colour preset: those change what the monitor does next.
    private static let provable: Set<DDC.Control> = [.brightness, .contrast, .red, .green, .blue, .volume]
    private init(_ service: CFTypeRef) { self.service = service }

    /// Every external monitor's cable, and what the monitor at the other end says it is.
    static func all() async -> [(link: MonitorLink, edid: EDID?)] {
        await Task.detached {
            guard let create = HiddenFunctions.create, HiddenFunctions.read != nil, HiddenFunctions.write != nil else { return [] }
            var it = io_iterator_t()
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &it) == KERN_SUCCESS else { return [] }
            defer { IOObjectRelease(it) }
            var found: [(MonitorLink, EDID?)] = []
            while case let s = IOIteratorNext(it), s != 0 {
                defer { IOObjectRelease(s) }
                guard IORegistryEntryCreateCFProperty(s, "Location" as CFString, nil, 0)?.takeRetainedValue() as? String == "External",
                      let service = create(nil, s)?.takeRetainedValue() else { continue }
                let link = MonitorLink(service)
                found.append((link, link.queue.sync { link.describe() }))
            }
            return found
        }.value
    }

    private func describe() -> EDID? {
        for _ in 0..<3 {
            var b = [UInt8](repeating: 0, count: 128)
            if HiddenFunctions.read?(service, 0x50, 0, &b, 128) == KERN_SUCCESS, let e = EDID(b) { return e }
            usleep(20_000)
        }
        return nil
    }

    /// Sends the newest value of each control, a few a second at most.
    func change(_ c: DDC.Control, to v: Int) { queue.async { [self] in changes.put(c, v); if Self.provable.contains(c) { unproven[c] = (v, 0) }; pump() } }
    private func pump() {
        guard !isWaiting, !isClosed else { return }
        guard let wait = changes.wait(at: ProcessInfo.processInfo.systemUptime) else { prove(); return }
        isWaiting = true
        queue.asyncAfter(deadline: .now() + wait) { [self] in
            isWaiting = false
            if !isClosed, let c = changes.take(at: ProcessInfo.processInfo.systemUptime) { send(DDC.set(c.control, to: c.value)) }
            pump()
        }
    }

    /// Once things are quiet, asks whether the changes arrived, and sends any that got lost again, twice at most.
    private func prove() {
        proof?.cancel()
        guard !unproven.isEmpty else { return }
        let work = DispatchWorkItem { [self] in
            guard !isClosed, changes.isEmpty else { return }
            let all = unproven; unproven = [:]
            for (c, sent) in all {
                guard let now = ask(c, tries: 3)?.now, now != sent.value, sent.again < 2 else { continue }
                unproven[c] = (sent.value, sent.again + 1); changes.put(c, sent.value)
            }
            if !changes.isEmpty { pump() }
        }
        proof = work
        queue.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    /// What the monitor says about these controls. Any it doesn't have are left out.
    func read(_ controls: [DDC.Control]) async -> [DDC.Control: DDC.Value] {
        await withCheckedContinuation { done in
            queue.async { [self] in
                var r: [DDC.Control: DDC.Value] = [:]
                for c in controls where !isClosed {
                    // Worth more patience at first. If that gets nothing, the rest won't answer either.
                    if let v = ask(c, tries: r.isEmpty ? 5 : 3) { r[c] = v } else if r.isEmpty { break }
                }
                done.resume(returning: r)
            }
        }
    }

    /// For quitting: sends these now, after anything still waiting, and waits, but not for long.
    func finish(_ last: [(DDC.Control, Int)]) {
        let done = DispatchSemaphore(value: 0)
        queue.async { [self] in
            let last = changes.finish(with: last); unproven = [:]
            for (c, v) in last { send(DDC.set(c, to: v)); usleep(UInt32(ChangeQueue.spacing * 1_000_000)) }
            for (c, v) in last where Self.provable.contains(c) { if let now = ask(c, tries: 1)?.now, now != v { send(DDC.set(c, to: v)) } }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1.5)
    }
    /// Nothing more goes out, so a newer link to the same monitor has it to itself.
    func close() { queue.async { [self] in isClosed = true; changes.clear(); unproven = [:] } }

    private func send(_ message: [UInt8]) {
        var m = message
        // Twice, because monitors miss messages. They can also report a failure for one they obeyed.
        for _ in 0..<2 { usleep(10_000); _ = HiddenFunctions.write?(service, DDC.chip, DDC.address, &m, UInt32(m.count)) }
    }
    private func ask(_ c: DDC.Control, tries: Int) -> DDC.Value? {
        for _ in 0..<tries {
            send(DDC.get(c))
            usleep(50_000)
            var reply = [UInt8](repeating: 0, count: DDC.replyLength)
            if HiddenFunctions.read?(service, DDC.chip, DDC.address, &reply, UInt32(reply.count)) == KERN_SUCCESS, let v = DDC.read(reply, c) { return v }
            usleep(20_000)
        }
        return nil
    }
}
