import AppKit
import ScurryCore

/// The brightness and volume keys. Only these special keys reach Scurry: letters and everything else typed are never in the mask.
final class MediaKeys: @unchecked Sendable {
    enum Key: Int { case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7 }
    /// Returns false to leave the key to macOS. Called on the keys' own thread, so it has to be quick.
    private let handler: @Sendable (Key, _ isFine: Bool) -> Bool
    private var tap: CFMachPort?, source: CFRunLoopSource?, loop: CFRunLoop?
    /// A key that went down with Scurry also comes up with Scurry.
    private var taken = Set<Int>()
    init(_ handler: @escaping @Sendable (Key, Bool) -> Bool) { self.handler = handler }
    deinit { stop() }
    var isRunning: Bool { tap != nil }

    func start() {
        guard tap == nil else { return }
        let callback: CGEventTapCallBack = { _, type, event, info in
            Unmanaged<MediaKeys>.fromOpaque(info!).takeUnretainedValue().handle(type, event) ? Unmanaged.passUnretained(event) : nil
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: 1 << SpecialKey.eventType, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()),
              let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return }
        self.tap = tap; self.source = source
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [self] in
            let mine = CFRunLoopGetCurrent()!
            loop = mine
            CFRunLoopAddSource(mine, source, .commonModes)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "Scurry keys"; thread.qualityOfService = .userInteractive
        thread.start(); ready.wait()
    }
    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap)
        if let loop { CFRunLoopStop(loop) }
        self.tap = nil; source = nil; loop = nil
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { taken = []; if let tap { CGEvent.tapEnable(tap: tap, enable: true) }; return true }
        // Scurry presses these keys too, and mustn't answer itself.
        guard event.getIntegerValueField(.eventSourceUserData) != InputEngine.ownEventMark,
              let pressed = SpecialKey(event), let key = Key(rawValue: pressed.code) else { return true }
        guard pressed.isDown else { return taken.remove(pressed.code) == nil }
        if handler(key, event.flags.contains([.maskShift, .maskAlternate])) { taken.insert(pressed.code); return false }
        return true
    }
}
