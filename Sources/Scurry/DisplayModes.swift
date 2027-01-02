import AppKit
import ScurryCore

/// A resolution and refresh rate a display offers.
struct DisplayMode: Identifiable, Equatable {
    let mode: CGDisplayMode
    var id: String { "\(mode.width)x\(mode.height)x\(mode.pixelWidth)@\(mode.refreshRate)" }
    var isSharp: Bool { mode.pixelWidth > mode.width }
    var isNative: Bool { mode.ioFlags & 0x0200_0000 != 0 }
    var size: String { "\(mode.width) × \(mode.height)" }
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }

    static func all(_ d: CGDirectDisplayID) -> [DisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        var seen = Set<String>()
        return ((CGDisplayCopyAllDisplayModes(d, options) as? [CGDisplayMode]) ?? []).filter { $0.isUsableForDesktopGUI() }.map(DisplayMode.init)
            .sorted { ($0.mode.width, $0.mode.height, $0.isSharp ? 1 : 0, $0.mode.refreshRate) > ($1.mode.width, $1.mode.height, $1.isSharp ? 1 : 0, $1.mode.refreshRate) }
            .filter { seen.insert($0.id).inserted }
    }
    static func current(_ d: CGDirectDisplayID) -> DisplayMode? { CGDisplayCopyDisplayMode(d).map(DisplayMode.init) }

    /// `keeping` makes it last. Otherwise macOS goes back by itself when Scurry quits, or if it crashes.
    @discardableResult static func set(_ m: DisplayMode, on d: CGDirectDisplayID, keeping: Bool) -> Bool {
        configure(keeping) { CGConfigureDisplayWithDisplayMode($0, d, m.mode, nil) == .success }
    }
    @discardableResult static func configure(_ keeping: Bool, _ change: (CGDisplayConfigRef?) -> Bool) -> Bool {
        var c: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&c) == .success else { return false }
        guard change(c) else { CGCancelDisplayConfiguration(c); return false }
        return CGCompleteDisplayConfiguration(c, keeping ? .permanently : .forAppOnly) == .success
    }

    /// Changes the mode, then goes back unless someone says the picture is fine.
    @MainActor static func tryOut(_ m: DisplayMode, on d: CGDirectDisplayID, name: String) -> Bool {
        guard let old = current(d), old != m else { return true }
        guard set(m, on: d, keeping: false) else { return false }
        set(keeps(L("Keep this resolution on \(name)?")) ? m : old, on: d, keeping: true)
        return true
    }
    /// Asks, and answers no by itself after 15 seconds.
    @MainActor static func keeps(_ question: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = question
        alert.informativeText = L("If you can't see this, wait. It goes back by itself in 15 seconds.")
        alert.addButton(withTitle: L("Go Back")); alert.addButton(withTitle: L("Keep"))
        let timer = Timer(timeInterval: 15, repeats: false) { _ in MainActor.assumeIsolated { NSApp.abortModal() } }
        RunLoop.main.add(timer, forMode: .modalPanel)
        NSApp.activate()
        let keeps = alert.runModal() == .alertSecondButtonReturn
        timer.invalidate(); alert.window.orderOut(nil)
        return keeps
    }

    /// Starts the picture again by leaving its mode for a moment, which wakes most monitors that stay black.
    @MainActor static func restart(_ d: CGDirectDisplayID) async -> Bool {
        guard let now = current(d) else { return false }
        let others = all(d).filter { $0 != now }
        guard let other = others.first(where: { $0.mode.width == now.mode.width && $0.mode.height == now.mode.height && $0.isSharp == now.isSharp }) ?? others.first(where: { $0.mode.width <= now.mode.width }),
              set(other, on: d, keeping: false) else { return false }
        try? await Task.sleep(for: .seconds(1.5))
        return set(now, on: d, keeping: true)
    }

    /// Copies a picture that Scurry draws for it alone.
    static func isSharpened(_ d: CGDirectDisplayID) -> Bool { let s = CGDisplayMirrorsDisplay(d); return s != kCGNullDirectDisplay && CGDisplayVendorNumber(s) == VirtualScreen.vendor }

    static func check(_ d: CGDirectDisplayID) -> DisplayCheck {
        var c = DisplayCheck()
        let all = all(d)
        if let m = current(d)?.mode {
            c.width = m.width; c.height = m.height; c.pixelWidth = m.pixelWidth; c.pixelHeight = m.pixelHeight; c.hertz = m.refreshRate
            c.mostHertz = all.filter { $0.mode.width == m.width && $0.mode.height == m.height && $0.mode.pixelWidth == m.pixelWidth }.map(\.mode.refreshRate).max() ?? 0
        }
        if let n = all.filter(\.isNative).max(by: { $0.mode.pixelWidth < $1.mode.pixelWidth }) { c.nativeWidth = n.mode.pixelWidth; c.nativeHeight = n.mode.pixelHeight }
        let mm = CGDisplayScreenSize(d); c.inches = hypot(mm.width, mm.height) / 25.4
        c.isBuiltIn = CGDisplayIsBuiltin(d) != 0
        // The source of a mirrored set runs as it likes. The others follow it.
        c.isMirrored = CGDisplayMirrorsDisplay(d) != kCGNullDirectDisplay && !isSharpened(d)
        return c
    }
}

/// Colour profiles, through Apple's own ColorSync.
enum ColourProfiles {
    struct Profile: Identifiable, Hashable, Sendable { var id: String { path }; var name: String, path: String }

    /// Profiles made for screens, by name.
    static func installed() -> [Profile] {
        var seen = Set<String>()
        return ["/Library/ColorSync/Profiles", NSHomeDirectory() + "/Library/ColorSync/Profiles", "/System/Library/ColorSync/Profiles"].flatMap { folder -> [Profile] in
            (FileManager.default.enumerator(atPath: folder)?.allObjects as? [String] ?? []).filter { ["icc", "icm"].contains(($0 as NSString).pathExtension.lowercased()) }.compactMap { file in
                let url = URL(fileURLWithPath: folder + "/" + file)
                guard let h = try? FileHandle(forReadingFrom: url), let head = try? h.read(upToCount: 20), head.count == 20,
                      head[12..<16].elementsEqual("mntr".utf8), head[16..<20].elementsEqual("RGB ".utf8),
                      let p = ColorSyncProfileCreateWithURL(url as CFURL, nil)?.takeRetainedValue() else { return nil }
                return Profile(name: ColorSyncProfileCopyDescriptionString(p)?.takeRetainedValue() as String? ?? url.deletingPathExtension().lastPathComponent, path: url.path)
            }
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }.filter { seen.insert($0.name).inserted }
    }
    /// The one someone chose for this display, or nil if it uses its own.
    static func chosen(on d: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(d)?.takeRetainedValue(),
              let info = ColorSyncDeviceCopyDeviceInfo(kColorSyncDisplayDeviceClass.takeUnretainedValue(), uuid)?.takeRetainedValue() as? [String: Any],
              let custom = info[kColorSyncCustomProfiles.takeUnretainedValue() as String] as? [String: Any] else { return nil }
        let usual = (info[kColorSyncFactoryProfiles.takeUnretainedValue() as String] as? [String: Any])?[kColorSyncDeviceDefaultProfileID.takeUnretainedValue() as String] as? String
        let value = usual.flatMap { custom[$0] } ?? custom.values.first
        return (value as? URL)?.path ?? (value as? String).flatMap { URL(string: $0)?.path }
    }
    /// nil goes back to the one that came with the display.
    @discardableResult static func use(_ path: String?, on d: CGDirectDisplayID) -> Bool {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(d)?.takeRetainedValue() else { return false }
        if let path, !FileManager.default.fileExists(atPath: path) { return false }
        let value: Any = path.map { URL(fileURLWithPath: $0) as CFURL } ?? kCFNull as Any
        let change: [String: Any] = [kColorSyncDeviceDefaultProfileID.takeUnretainedValue() as String: value,
                                     kColorSyncProfileUserScope.takeUnretainedValue() as String: kCFPreferencesCurrentUser]
        return ColorSyncDeviceSetCustomProfiles(kColorSyncDisplayDeviceClass.takeUnretainedValue(), uuid, change as CFDictionary)
    }
}
