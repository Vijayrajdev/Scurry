import IOKit.hid
import IOKit.hidsystem
import ScurryCore
import SwiftUI

struct ConnectedKeyboard: Identifiable, Equatable {
    var keyboard: KeyboardID, name: String, connection: String, battery: Int?
    var id: KeyboardID { keyboard }
    var isBluetooth: Bool { connection.hasPrefix("Bluetooth") }
}

/// Gives macOS the list of changed keys for each keyboard. macOS does the changing, so Scurry never sees what's typed.
@MainActor final class KeyboardSwaps {
    private let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    /// Kept on disk, so a crash is tidied up the next time Scurry opens.
    private var records: [SwapRecord] = UserDefaults.standard.data(forKey: saved).flatMap { try? JSONDecoder().decode([SwapRecord].self, from: $0) } ?? []
    private static let saved = "changedKeys"
    private static let property = "UserKeyMapping" as CFString, from = "HIDKeyboardModifierMappingSrc", to = "HIDKeyboardModifierMappingDst"

    private struct Service { var service: IOHIDServiceClient, keyboard: ConnectedKeyboard }

    private func services() -> [Service] {
        ((IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient]) ?? []).compactMap { s in
            guard IOHIDServiceClientConformsTo(s, 1, 6) != 0 else { return nil }
            func value<T>(_ k: String) -> T? { IOHIDServiceClientCopyProperty(s, k as CFString) as? T }
            let name: String = value("Product") ?? "", builtIn = (value("Built-In") as Int?) == 1
            // Made by other apps, not by a keyboard.
            guard !name.contains("Virtual"), builtIn || !name.isEmpty else { return nil }
            let id = KeyboardID(vendor: value("VendorID") ?? 0, product: value("ProductID") ?? 0, isBuiltIn: builtIn)
            return Service(service: s, keyboard: ConnectedKeyboard(keyboard: id, name: builtIn ? L("Built-in keyboard") : name, connection: value("Transport") ?? "", battery: value("BatteryPercent")))
        }
    }

    func connected() -> [ConnectedKeyboard] {
        var seen = Set<KeyboardID>()
        return services().map(\.keyboard).filter { seen.insert($0.keyboard).inserted }.sorted { ($0.keyboard.isBuiltIn ? 1 : 0, $0.name) < ($1.keyboard.isBuiltIn ? 1 : 0, $1.name) }
    }

    /// Cheap enough to repeat: nothing is sent when the list is already right. Returns the keyboards that refused.
    @discardableResult func apply(_ wanted: (KeyboardID) -> [KeySwap]) -> Set<KeyboardID> {
        var refused = Set<KeyboardID>(), lists: [(Service, [KeySwap], [KeySwap])] = [], next = records
        for s in services() {
            let id = s.keyboard.keyboard, want = wanted(id), now = Self.read(s.service)
            guard !want.isEmpty || records.contains(where: { $0.keyboard == id }) else { continue }
            var record = records.first { $0.keyboard == id } ?? SwapRecord(keyboard: id)
            let list = record.list(wanted: want, current: now)
            if let i = next.firstIndex(where: { $0.keyboard == id }) { next[i] = record } else { next.append(record) }
            if Set(list) != Set(now) { lists.append((s, list, want)) }
        }
        // Written down before anything changes.
        if !lists.isEmpty || next != records { save(next) }
        for (s, list, want) in lists {
            let value = list.map { [Self.from: NSNumber(value: $0.from.rawValue), Self.to: NSNumber(value: $0.to.rawValue)] }
            _ = IOHIDServiceClientSetProperty(s.service, Self.property, value as CFArray)
            if !Set(want).isSubset(of: Self.read(s.service)) { refused.insert(s.keyboard.keyboard) }
        }
        let connected = Set(services().map(\.keyboard.keyboard))
        // Unplugging a keyboard already puts its keys back.
        save(records.filter { !$0.ours.isEmpty && connected.contains($0.keyboard) })
        return refused
    }
    /// Another app's changes, or macOS's own from its Modifier Keys settings, on the same keyboard.
    func others(on id: KeyboardID) -> [KeySwap] {
        let ours = records.first { $0.keyboard == id }?.ours ?? []
        return services().filter { $0.keyboard.keyboard == id }.flatMap { Self.read($0.service) }.filter { !ours.contains($0) }
    }

    private func save(_ new: [SwapRecord]) {
        guard new != records else { return }
        records = new
        if new.isEmpty { UserDefaults.standard.removeObject(forKey: Self.saved) } else { UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: Self.saved) }
        UserDefaults.standard.synchronize()
    }
    private static func read(_ s: IOHIDServiceClient) -> [KeySwap] {
        ((IOHIDServiceClientCopyProperty(s, property) as? [[String: Any]]) ?? []).compactMap { d in
            guard let a = d[from] as? NSNumber, let b = d[to] as? NSNumber else { return nil }
            return KeySwap(Key(rawValue: a.uint64Value), Key(rawValue: b.uint64Value))
        }
    }
}
