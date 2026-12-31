// Draws Resources/AppIcon.icns. Run: swift scripts/make-icon.swift Resources/AppIcon.icns
import AppKit

func color(_ h: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
}
func png(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()
    NSGradient(starting: color(0x7A1FD0), ending: color(0x35006F))!
        .draw(in: NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185), angle: -90)
    let body = NSBezierPath(roundedRect: NSRect(x: 352, y: 232, width: 320, height: 560), xRadius: 160, yRadius: 160)
    NSColor.white.withAlphaComponent(0.22).setFill(); body.fill()
    NSColor.white.withAlphaComponent(0.9).setStroke(); body.lineWidth = 22; body.stroke()
    color(0xF000D8).setFill()
    NSBezierPath(roundedRect: NSRect(x: 484, y: 570, width: 56, height: 140), xRadius: 28, yRadius: 28).fill()
    return rep.representation(using: .png, properties: [:])!
}
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let set = FileManager.default.temporaryDirectory.appendingPathComponent("Scurry-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try png(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try png(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
let p = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", out.path])
p.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
