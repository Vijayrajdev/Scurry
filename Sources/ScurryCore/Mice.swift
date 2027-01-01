import Foundation

/// A model of mouse. Two of the same model count as one.
public struct MouseID: Codable, Hashable, Sendable {
    public var vendor: Int, product: Int
    public init(vendor: Int, product: Int) { self.vendor = vendor; self.product = product }
}

/// A mouse with settings of its own. nil follows what every mouse does.
public struct MouseSettings: Codable, Hashable, Sendable {
    public var mouse: MouseID
    public var name: String
    public var pointerSpeed: Double?
    public var acceleration: Bool?
    public init(mouse: MouseID, name: String) { self.mouse = mouse; self.name = name }
}

/// What to tell macOS about one mouse. nil means whatever System Settings says.
public struct PointerChoice: Equatable, Sendable {
    public var speed: Double?, acceleration: Bool?
    public init(speed: Double? = nil, acceleration: Bool? = nil) { self.speed = speed; self.acceleration = acceleration }
}

extension AppConfig {
    public func hasOwnSettings(_ mouse: MouseID) -> Bool { mice.contains { $0.mouse == mouse } }

    public mutating func addMouse(_ mouse: MouseID, name: String) {
        if !hasOwnSettings(mouse) { mice.append(MouseSettings(mouse: mouse, name: name)) }
    }
    public mutating func removeMouse(_ mouse: MouseID) {
        mice.removeAll { $0.mouse == mouse }
        mouseProfiles.removeAll { $0.mouse == mouse }
    }

    public func pointer(for mouse: MouseID?) -> PointerChoice {
        let own = mouse.flatMap { m in mice.first { $0.mouse == m } }
        return PointerChoice(speed: own?.pointerSpeed ?? pointerSpeed, acceleration: own?.acceleration ?? acceleration)
    }

    /// Every set of settings that applies, from the most general to the most particular:
    /// all apps, this mouse, this app, then this app with this mouse.
    public func chain(app: String?, mouse: MouseID?) -> [Profile] {
        let mouse = mouse.flatMap { hasOwnSettings($0) ? $0 : nil }
        func own(_ app: String?) -> Profile? { mouse.flatMap { m in mouseProfiles.first { $0.mouse == m && $0.bundleID == app } } }
        return [defaultProfile, own(nil), app.flatMap { id in appProfiles.first { $0.bundleID == id } }, app.flatMap { own($0) }].compactMap { $0 }
    }

    /// The settings for exactly this app and mouse, empty if nothing is set yet.
    public func profile(app: Profile?, mouse: MouseID?) -> Profile {
        guard let mouse, hasOwnSettings(mouse) else { return app ?? defaultProfile }
        if let p = mouseProfiles.first(where: { $0.mouse == mouse && $0.bundleID == app?.bundleID }) { return p }
        var p = Profile(name: app?.name ?? "All apps", bundleID: app?.bundleID)
        p.mouse = mouse
        return p
    }
    public mutating func setProfile(_ p: Profile) {
        if let mouse = p.mouse {
            mouseProfiles.removeAll { $0.mouse == mouse && $0.bundleID == p.bundleID }
            if p.scroll != nil || !p.mappings.isEmpty || p.isOff { mouseProfiles.append(p) }
        } else if let i = appProfiles.firstIndex(where: { $0.id == p.id }) { appProfiles[i] = p }
        else if p.id == defaultProfile.id { defaultProfile = p }
    }
    public mutating func removeApp(_ id: String) {
        appProfiles.removeAll { $0.bundleID == id }
        mouseProfiles.removeAll { $0.bundleID == id }
    }
}
