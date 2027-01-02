import ScurryCore
import AppKit

/// A display that exists only in memory. A monitor copies it, which makes macOS draw four times as many points as usual and
/// fit them to the monitor's pixels. macOS has this for its own use and doesn't document it, so everything is looked up by
/// name and made only if it's all there. It goes away with Scurry, and then the monitor shows its own picture again.
@MainActor final class VirtualScreen {
    private static let names = ["CGVirtualDisplay", "CGVirtualDisplayDescriptor", "CGVirtualDisplaySettings", "CGVirtualDisplayMode"]
    private static let make = NSSelectorFromString("initWithDescriptor:"), apply = NSSelectorFromString("applySettings:"), size = NSSelectorFromString("initWithWidth:height:refreshRate:"), alloc = NSSelectorFromString("alloc")
    /// Every class and every part of it that's used here.
    static let isPossible: Bool = {
        let c = names.map { NSClassFromString($0) as? NSObject.Type }
        guard let d = c[0], let i = c[1], let s = c[2], let m = c[3] else { return false }
        func has(_ t: NSObject.Type, _ all: [String]) -> Bool { all.allSatisfy { t.instancesRespond(to: NSSelectorFromString($0)) } }
        return has(d, ["initWithDescriptor:", "applySettings:", "displayID"]) && has(m, ["initWithWidth:height:refreshRate:"]) && has(s, ["setModes:", "setHiDPI:"])
            && has(i, ["setName:", "setMaxPixelsWide:", "setMaxPixelsHigh:", "setSizeInMillimeters:", "setVendorID:", "setProductID:", "setSerialNum:", "setQueue:"])
    }()

    private let display: NSObject
    let id: CGDirectDisplayID
    /// Scurry's own number, so these are never mistaken for a real monitor.
    nonisolated static let vendor: UInt32 = 0x5343

    /// `width` and `height` are in points. Twice as many pixels are drawn each way.
    init?(name: String, width: Int, height: Int, hertz: Double, millimetres: CGSize, serial: UInt32) {
        guard Self.isPossible, let descriptor = (NSClassFromString(Self.names[1]) as? NSObject.Type)?.init(), let settings = (NSClassFromString(Self.names[2]) as? NSObject.Type)?.init() else { return nil }
        for (k, v) in ["name": name, "maxPixelsWide": UInt32(width * 2), "maxPixelsHigh": UInt32(height * 2), "sizeInMillimeters": NSValue(size: millimetres),
                       "vendorID": Self.vendor, "productID": UInt32(1), "serialNum": serial, "queue": DispatchQueue.main] as [String: Any] { descriptor.setValue(v, forKey: k) }
        typealias MakeMode = @convention(c) (AnyObject, Selector, UInt32, UInt32, Double) -> Unmanaged<NSObject>?
        typealias MakeDisplay = @convention(c) (AnyObject, Selector, AnyObject) -> Unmanaged<NSObject>?
        typealias Apply = @convention(c) (AnyObject, Selector, AnyObject) -> Bool
        func new(_ n: String) -> AnyObject? { (NSClassFromString(n) as AnyObject?)?.perform(Self.alloc)?.takeUnretainedValue() }
        func call<T>(_ o: AnyObject, _ s: Selector, _ t: T.Type) -> T? { class_getMethodImplementation(type(of: o), s).map { unsafeBitCast($0, to: t) } }
        guard let m = new(Self.names[3]), let mode = call(m, Self.size, MakeMode.self)?(m, Self.size, UInt32(width), UInt32(height), hertz)?.takeUnretainedValue(),
              let d = new(Self.names[0]), let made = call(d, Self.make, MakeDisplay.self)?(d, Self.make, descriptor)?.takeUnretainedValue() else { return nil }
        settings.setValue([mode], forKey: "modes"); settings.setValue(UInt32(1), forKey: "hiDPI")
        guard call(made, Self.apply, Apply.self)?(made, Self.apply, settings) == true, let n = (made.value(forKey: "displayID") as? NSNumber)?.uint32Value, n != 0 else { return nil }
        display = made; id = n
    }
}

/// Switches a display off for macOS, as if its cable were out. macOS doesn't document this.
@MainActor enum DisplaySwitch {
    private typealias Enable = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Bool) -> Int32
    private static let enable: Enable? = {
        for (library, name) in [("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", "SLSConfigureDisplayEnabled"), ("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", "CGSConfigureDisplayEnabled")] {
            if let h = dlopen(library, RTLD_LAZY), let s = dlsym(h, name) { return unsafeBitCast(s, to: Enable.self) }
        }
        return nil
    }()
    static var isPossible: Bool { enable != nil }
    @discardableResult static func set(_ d: CGDirectDisplayID, on: Bool) -> Bool {
        guard let enable else { return false }
        var c: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&c) == .success else { return false }
        guard enable(c, d, on) == 0 else { CGCancelDisplayConfiguration(c); return false }
        return CGCompleteDisplayConfiguration(c, .forAppOnly) == .success
    }

    // macOS doesn't bring a display back when the app that switched it off goes away. So while one is off, a second copy of
    // Scurry waits, does nothing else, and switches it on again if the first one ends without doing so.
    private static var helper: (process: Process, line: Pipe)?
    static let helperWord = "--bring-displays-back"
    static func guardAgainstCrash(_ off: [CGDirectDisplayID]) {
        helper?.process.terminate(); helper = nil
        guard !off.isEmpty, let me = Bundle.main.executableURL else { return }
        let p = Process(), line = Pipe()
        p.executableURL = me; p.arguments = [helperWord] + off.map(String.init); p.standardInput = line; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        if (try? p.run()) != nil { helper = (p, line) }
    }
    /// The second copy's whole life. Its input ends when the first one does, however that happens.
    static func wait(_ ids: [CGDirectDisplayID]) {
        _ = FileHandle.standardInput.readDataToEndOfFile()
        for d in ids { set(d, on: true) }
    }
}
