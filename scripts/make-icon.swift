// Draws the app icon. Run: swift scripts/make-icon.swift Resources/AppIcon.icns site/icon.png
// A mouse in two halves that fit together along one smooth S: your Mac, and the things you plug in to it.
import AppKit
import SwiftUI

func color(_ h: Int, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
let space = CGColorSpace(name: CGColorSpace.sRGB)!, c: CGFloat = 512
func gradient(_ stops: [(CGColor, CGFloat)]) -> CGGradient { CGGradient(colorsSpace: space, colors: stops.map(\.0) as CFArray, locations: stops.map(\.1))! }
func pill(_ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath { CGPath(roundedRect: CGRect(x: c - w / 2, y: y - h / 2, width: w, height: h), cornerWidth: w / 2, cornerHeight: w / 2, transform: nil) }

/// Apple's rounded square: 824 wide in a picture of 1024, with corners that ease into the sides.
func tile(_ inset: CGFloat = 0) -> CGPath { RoundedRectangle(cornerRadius: 190 - inset, style: .continuous).path(in: CGRect(x: 100, y: 100, width: 824, height: 824).insetBy(dx: inset, dy: inset)).cgPath }
/// One half of the mouse. Turned upside down, the line between them is the same, so both halves match.
func half(upper: Bool, width w: CGFloat, height h: CGFloat, gap: CGFloat) -> CGPath {
    let s: CGFloat = upper ? 1 : -1, y = c + s * gap / 2, bend = w * 0.3125, p = CGMutablePath()
    p.move(to: CGPoint(x: c - w, y: c + s * h)); p.addLine(to: CGPoint(x: c - w, y: y)); p.addLine(to: CGPoint(x: c - w / 2, y: y))
    p.addCurve(to: CGPoint(x: c, y: y), control1: CGPoint(x: c - w * 0.446, y: y - bend), control2: CGPoint(x: c - w * 0.161, y: y - bend))
    p.addCurve(to: CGPoint(x: c + w / 2, y: y), control1: CGPoint(x: c + w * 0.161, y: y + bend), control2: CGPoint(x: c + w * 0.446, y: y + bend))
    p.addLine(to: CGPoint(x: c + w, y: y)); p.addLine(to: CGPoint(x: c + w, y: c + s * h)); p.closeSubpath()
    return p.intersection(pill(c, w, h))
}

func png(_ px: Int) -> Data {
    let g = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let k = CGFloat(px) / 1024, small = px <= 32
    g.scaleBy(x: k, y: k); g.interpolationQuality = .high
    func fill(_ p: CGPath, _ from: Int, _ to: Int, shadow: Bool = false) {
        let b = p.boundingBoxOfPath
        if shadow, px > 64 { g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -14 * k), blur: 34 * k, color: color(0x14002E, 0.45)); g.addPath(p); g.setFillColor(color(from)); g.fillPath(); g.restoreGState() }
        g.saveGState(); g.addPath(p); g.clip(); g.drawLinearGradient(gradient([(color(from), 0), (color(to), 1)]), start: CGPoint(x: 0, y: b.maxY), end: CGPoint(x: 0, y: b.minY), options: []); g.restoreGState()
    }
    // The shadow every Mac icon has.
    if !small { g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 22 * k, color: color(0, 0.3)); g.addPath(tile()); g.setFillColor(color(0x35006F)); g.fillPath(); g.restoreGState() }
    fill(tile(), 0x5A14B0, 0x2C005E)
    let w: CGFloat = small ? 430 : 384, h: CGFloat = small ? 630 : 576, gap: CGFloat = small ? 52 : 32
    fill(half(upper: false, width: w, height: h, gap: gap), 0xFF2BE6, 0xD800C4, shadow: true)
    fill(half(upper: true, width: w, height: h, gap: gap), 0xFFFFFF, 0xE9DEFA, shadow: true)
    g.addPath(pill(c + h * 0.29, small ? 70 : 48, small ? 140 : 116)); g.setFillColor(color(0x35006F)); g.fillPath()
    // A thin line of light around the edge, as on glass.
    if px > 64 {
        g.addPath(tile()); g.addPath(tile(4)); g.clip(using: .evenOdd)
        g.drawLinearGradient(gradient([(color(0xFFFFFF, 0.5), 0), (color(0xFFFFFF, 0.05), 0.5), (color(0xFFFFFF, 0.14), 1)]), start: CGPoint(x: c, y: 924), end: CGPoint(x: c, y: 100), options: [])
    }
    return NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
if CommandLine.arguments.count > 2 { try png(512).write(to: URL(fileURLWithPath: CommandLine.arguments[2])) }
let set = FileManager.default.temporaryDirectory.appendingPathComponent("Scurry-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try png(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try png(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
if CommandLine.arguments.count > 3 { try? FileManager.default.copyItem(at: set, to: URL(fileURLWithPath: CommandLine.arguments[3])) }
let p = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", out.path])
p.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
