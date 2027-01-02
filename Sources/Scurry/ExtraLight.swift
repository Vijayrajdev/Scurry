import AppKit
import IOKit.ps
import Metal
import QuartzCore
import ScurryCore

/// Lets Apple's brightest screens go past their usual white, as they do for HDR films. A clear layer over the screen asks for
/// more light, and it gives way to heat and a low battery.
@MainActor final class ExtraLightController: ObservableObject {
    /// What's being asked for now. nil if it's off or resting.
    @Published private(set) var now: Double?
    private var wanted: Double?, panel: NSPanel?, light: Layer?, timer: Timer?, observers: [NSObjectProtocol] = []

    /// Screens that can go much brighter than white. Ordinary ones report 1 or 2.
    private static var screen: NSScreen? { NSScreen.screens.first { $0.maximumPotentialExtendedDynamicRangeColorComponentValue >= 3 && $0.display.map { CGDisplayIsBuiltin($0) != 0 } == true } }
    static var isPossible: Bool { screen != nil }

    func want(_ v: Double?) {
        guard v != wanted else { return }
        wanted = v
        if v == nil { stop(); return }
        if observers.isEmpty {
            for n in [ProcessInfo.thermalStateDidChangeNotification, NSApplication.didChangeScreenParametersNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.look() } })
            }
            let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
            t.tolerance = 10; RunLoop.main.add(t, forMode: .common); timer = t
        }
        look()
    }
    func stop() {
        wanted = nil; timer?.invalidate(); timer = nil
        observers.forEach(NotificationCenter.default.removeObserver); observers = []
        hide()
    }
    private func hide() { panel?.orderOut(nil); panel = nil; light = nil; if now != nil { now = nil } }

    private func look() {
        let power = Self.power()
        guard let screen = Self.screen, let level = ExtraLight.allowed(wanted: wanted, headroom: screen.maximumPotentialExtendedDynamicRangeColorComponentValue, heat: ProcessInfo.processInfo.thermalState.rawValue, battery: power.battery, isPluggedIn: power.isPluggedIn) else { hide(); return }
        if panel == nil {
            guard let l = Layer() else { return }
            let v = NSView(); v.wantsLayer = true; v.layer = l.layer
            let p = ScreenCovers.make(screen.frame, v)
            p.level = .screenSaver; p.sharingType = .none
            p.orderFrontRegardless()
            panel = p; light = l
        }
        panel?.setFrame(screen.frame, display: true)
        light?.draw(level)
        if now != level { now = level }
    }
    private static func power() -> (battery: Double?, isPluggedIn: Bool) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let all = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return (nil, true) }
        for s in all {
            guard let d = IOPSGetPowerSourceDescription(info, s)?.takeUnretainedValue() as? [String: Any], let n = d[kIOPSCurrentCapacityKey] as? Double, let m = d[kIOPSMaxCapacityKey] as? Double, m > 0 else { continue }
            return (n / m, d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return (nil, true)
    }

    /// One flat colour brighter than white, multiplied with whatever is under it.
    private final class Layer {
        let layer = CAMetalLayer(), queue: MTLCommandQueue
        init?() {
            guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
            self.queue = queue
            layer.device = device; layer.pixelFormat = .rgba16Float; layer.wantsExtendedDynamicRangeContent = true
            layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3); layer.isOpaque = false
            layer.compositingFilter = "multiplyBlendMode"; layer.drawableSize = CGSize(width: 8, height: 8); layer.contentsGravity = .resize
        }
        func draw(_ v: Double) {
            guard let d = layer.nextDrawable(), let b = queue.makeCommandBuffer() else { return }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = d.texture; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
            pass.colorAttachments[0].clearColor = MTLClearColor(red: v, green: v, blue: v, alpha: 1)
            b.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
            b.present(d); b.commit()
        }
    }
}
