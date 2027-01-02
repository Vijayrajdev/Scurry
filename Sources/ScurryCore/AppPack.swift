import Foundation

/// Ready-made buttons for one app, from a file that comes with Scurry.
public struct AppPack: Codable, Hashable, Identifiable, Sendable {
    public struct Item: Codable, Hashable, Identifiable, Sendable {
        public var button: Int, trigger: Trigger, name: String
        public var keyCode: UInt16?, keys: [ModifierKey]?, system: SystemAction?
        public var id: String { "\(button) \(trigger.rawValue)" }
        /// Exactly one of a shortcut and something Scurry can do.
        public var action: Action? {
            if let system { return .system(system) }
            guard let keyCode, let key = Key.at(keyCode) else { return nil }
            let held = (keys ?? []).reduce(into: ModifierSet()) { $0.formUnion($1.set) }
            return .key(KeyCombo(keyCode: keyCode, modifiers: held.flags, label: held.symbols + (Self.signs[keyCode] ?? key.name)))
        }
        private static let signs: [UInt16: String] = [123: "←", 124: "→", 125: "↓", 126: "↑", 27: "-", 24: "=", 47: ".", 43: ",", 44: "/", 50: "`", 41: ";", 39: "'"]
    }
    public var id: String, name: String, bundleIDs: [String], summary: String, items: [Item]

    public static func read(_ data: Data) -> AppPack? {
        guard data.count < 100_000, let p = try? JSONDecoder().decode(AppPack.self, from: data), !p.items.isEmpty, !p.bundleIDs.isEmpty,
              p.items.allSatisfy({ (2...31).contains($0.button) && $0.action != nil }), Set(p.items.map(\.id)).count == p.items.count else { return nil }
        return p
    }
}

/// A pack someone added, with the exact buttons it changed and what those were before.
public struct AddedPack: Codable, Hashable, Identifiable, Sendable {
    public var id: String, bundleID: String
    public var added: [Mapping], replaced: [Mapping]
    /// The app wasn't in the list before.
    public var madeProfile: Bool
}

extension AppConfig {
    /// Buttons this app already has settings for, which a pack would change.
    public func conflicts(_ pack: AppPack, app: String) -> [AppPack.Item] {
        guard let p = appProfiles.first(where: { $0.bundleID == app }) else { return [] }
        return pack.items.filter { i in p.usesNormally(i.button) || p.mappings.contains { $0.button == i.button && $0.trigger == i.trigger && $0.held.isEmpty && $0.action != i.action } }
    }

    /// Adds a pack's buttons. Anything in `keeping` stays as it is.
    public mutating func add(_ pack: AppPack, app: String, name: String, keeping: Set<String> = []) {
        remove(pack: pack.id)
        let isNew = !appProfiles.contains { $0.bundleID == app }
        if isNew { appProfiles.append(Profile(name: name, bundleID: app)) }
        guard let n = appProfiles.firstIndex(where: { $0.bundleID == app }) else { return }
        var record = AddedPack(id: pack.id, bundleID: app, added: [], replaced: [], madeProfile: isNew)
        for i in pack.items where !keeping.contains(i.id) {
            guard let action = i.action else { continue }
            let clash: (Mapping) -> Bool = { $0.button == i.button && ($0.action == .passThrough || ($0.trigger == i.trigger && $0.held.isEmpty)) }
            record.replaced += appProfiles[n].mappings.filter(clash)
            appProfiles[n].mappings.removeAll(where: clash)
            let m = Mapping(button: i.button, trigger: i.trigger, action: action)
            appProfiles[n].mappings.append(m); record.added.append(m)
        }
        packs.append(record)
    }

    /// Takes a pack's buttons out and puts back what was there. Anything changed by hand since stays.
    public mutating func remove(pack id: String) {
        guard let record = packs.first(where: { $0.id == id }) else { return }
        packs.removeAll { $0.id == id }
        guard let n = appProfiles.firstIndex(where: { $0.bundleID == record.bundleID }) else { return }
        appProfiles[n].mappings.removeAll { m in record.added.contains { $0.button == m.button && $0.trigger == m.trigger && $0.held == m.held && $0.action == m.action } }
        for old in record.replaced where !appProfiles[n].mappings.contains(where: { $0.button == old.button && $0.trigger == old.trigger && $0.held == old.held }) { appProfiles[n].mappings.append(old) }
        let p = appProfiles[n]
        if record.madeProfile, p.mappings.isEmpty, p.scroll == nil, !p.isOff, p.brightness == nil { appProfiles.remove(at: n) }
    }
}

extension ModifierSet {
    /// In the order macOS writes them.
    public var symbols: String { (contains(.control) ? "⌃" : "") + (contains(.option) ? "⌥" : "") + (contains(.shift) ? "⇧" : "") + (contains(.command) ? "⌘" : "") }
}
