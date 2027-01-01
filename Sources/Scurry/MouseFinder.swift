import CoreGraphics
import IOKit
import ScurryCore
import os

/// Works out which mouse sent an event. macOS marks each one with the sender's number, though Apple doesn't document that,
/// so if the mark is missing and only one mouse is connected, it must be that one.
final class MouseFinder: @unchecked Sendable {
    private struct State { var known: [UInt64: MouseID?] = [:], only: MouseID?, connected = 0, ids: Set<UInt64> = [], last: MouseID?, isBlind = false }
    private let state = OSAllocatedUnfairLock(initialState: State())
    private let queue = DispatchQueue(label: "Scurry mice", qos: .userInitiated)
    private static let sender = CGEventField(rawValue: 87)

    /// The mouse used last, and whether events have arrived without saying where from while several mice are connected.
    var last: (mouse: MouseID?, isBlind: Bool) { state.withLock { ($0.last, $0.isBlind && $0.connected > 1) } }

    /// At once, for the input thread. A mouse it hasn't met is looked up for next time.
    func mouse(for event: CGEvent) -> MouseID? {
        let id = Self.sender.map { UInt64(bitPattern: event.getIntegerValueField($0)) } ?? 0
        let (mouse, isNew) = state.withLock { s -> (MouseID?, Bool) in
            if let found = s.known[id] { s.last = found ?? s.only; return (s.last, false) }
            s.last = s.only
            if id == 0 { s.isBlind = true; return (s.only, false) }
            s.known[id] = .some(nil)
            return (s.only, true)
        }
        if isNew { queue.async { [self] in if let found = Self.look(up: id) { state.withLock { $0.known[id] = found } } } }
        return mouse
    }

    /// Returns true if a mouse has gone since last time.
    @discardableResult func setConnected(_ mice: [UInt64: MouseID]) -> Bool {
        let models = Set(mice.values), ids = Set(mice.keys)
        return state.withLock { s in
            defer { s.ids = ids }
            for (id, m) in mice { s.known[id] = m }
            s.only = models.count == 1 ? models.first : nil
            s.connected = models.count
            return !s.ids.isSubset(of: ids)
        }
    }

    private static func look(up id: UInt64) -> MouseID? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(id))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func value(_ key: String) -> Int? {
            IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, nil, IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)) as? Int
        }
        guard let vendor = value("VendorID"), let product = value("ProductID") else { return nil }
        return MouseID(vendor: vendor, product: product)
    }
}
