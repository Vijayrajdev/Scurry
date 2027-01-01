import AppKit
import ScurryCore

/// Knows which app's window is at a point. Asking macOS can take a moment, so that happens on a queue of its own
/// and the input thread reads the latest answer. It learns where windows are and whose they are, not what's in them.
final class WindowLocator: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Scurry windows", qos: .userInteractive)
    private let lock = NSLock()
    private var spots: [WindowSpot] = []
    private var count = 0
    /// Only used on the queue.
    private var names: [pid_t: String] = [:]

    /// The latest known answer, at once.
    func window(at point: CGPoint) -> WindowSpot? { WindowSpot.at(point, in: lock.withLock { spots }) }
    /// Goes up each time it has looked again.
    var version: Int { lock.withLock { count } }

    func refresh(then: (@Sendable () -> Void)? = nil) {
        queue.async { [self] in
            var known: [pid_t: String] = [:]
            let found = Self.windows { pid in
                if let name = known[pid] { return name }
                // An app without an identifier still counts as a window in the way.
                let name = names[pid] ?? NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
                known[pid] = name
                return name
            }
            names = known
            lock.withLock { spots = found; count += 1 }
            then?()
        }
    }

    /// Everything on screen, from front to back. Not for the input thread.
    static func windows(name: (pid_t) -> String? = { _ in nil }) -> [WindowSpot] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        return list.compactMap { w in
            guard let layer = w[kCGWindowLayer] as? Int, WindowSpot.layers.contains(layer), let pid = w[kCGWindowOwnerPID] as? pid_t,
                  (w[kCGWindowAlpha] as? Double ?? 1) > 0, let bounds = w[kCGWindowBounds], CFGetTypeID(bounds as CFTypeRef) == CFDictionaryGetTypeID(),
                  let frame = CGRect(dictionaryRepresentation: bounds as! CFDictionary) else { return nil }
            return WindowSpot(frame: frame, layer: layer, app: name(pid), pid: pid, id: w[kCGWindowNumber] as? Int ?? 0)
        }
    }
}
