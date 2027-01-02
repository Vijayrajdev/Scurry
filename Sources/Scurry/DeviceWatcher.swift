import ScurryCore
import Foundation
import ScurryCore
import IOKit.hid

/// Hears from macOS when a mouse or keyboard is connected or taken away, so nothing has to keep looking.
/// It only learns that the device is there. Nothing it sends is read.
@MainActor final class DeviceWatcher {
    private let manager = IOHIDManagerCreate(nil, 0)
    private let changed: @MainActor () -> Void
    private var later: Task<Void, Never>?

    init(keyboards: Bool = false, _ changed: @escaping @MainActor () -> Void) {
        self.changed = changed
        IOHIDManagerSetDeviceMatching(manager, ["DeviceUsagePage": 1, "DeviceUsage": keyboards ? 6 : 2] as CFDictionary)
        let callback: IOHIDDeviceCallback = { me, _, _, _ in
            guard let me else { return }
            let watcher = Unmanaged<DeviceWatcher>.fromOpaque(me).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.noticed() }
        }
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, callback, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, callback, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    /// A new device needs a moment before its settings can be changed, so look again shortly after.
    private func noticed() {
        changed()
        later?.cancel()
        later = Task {
            for wait in [0.5, 2.0] {
                guard (try? await Task.sleep(for: .seconds(wait))) != nil else { return }
                changed()
            }
        }
    }
}
