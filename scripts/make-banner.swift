// Draws docs/banner.svg, the animated README banner, and site/hero.svg, the same art without a background. Run: swift scripts/make-banner.swift
// Letters are outlines, so the banner looks the same on computers without Apple's fonts.
import AppKit

let width = 1280.0, height = 560.0
func n(_ v: Double) -> String { String(format: "%.1f", v) }

func svg(_ path: CGPath, flip: (CGPoint) -> CGPoint) -> String {
    var d = ""
    path.applyWithBlock { e in
        let p = e.pointee.points
        func at(_ i: Int) -> String { let q = flip(p[i]); return "\(n(q.x)) \(n(q.y))" }
        switch e.pointee.type {
        case .moveToPoint: d += "M\(at(0))"
        case .addLineToPoint: d += "L\(at(0))"
        case .addQuadCurveToPoint: d += "Q\(at(0)) \(at(1))"
        case .addCurveToPoint: d += "C\(at(0)) \(at(1)) \(at(2))"
        case .closeSubpath: d += "Z"
        @unknown default: break
        }
    }
    return d
}

// The name, filling the width.
func line(_ size: Double) -> CTLine {
    CTLineCreateWithAttributedString(NSAttributedString(string: "SCURRY", attributes: [.font: NSFont.systemFont(ofSize: size, weight: .black, width: .compressed)]))
}
let inkWidth = CTLineGetBoundsWithOptions(line(100), .useGlyphPathBounds).width
let word = line(100 * (width - 200) / inkWidth), box = CTLineGetBoundsWithOptions(word, .useGlyphPathBounds)
let left = 100 - box.minX, top = 56.0
var letters = "", index = 0
for run in CTLineGetGlyphRuns(word) as! [CTRun] {
    let count = CTRunGetGlyphCount(run)
    var glyphs = [CGGlyph](repeating: 0, count: count), at = [CGPoint](repeating: .zero, count: count)
    CTRunGetGlyphs(run, CFRange(), &glyphs); CTRunGetPositions(run, CFRange(), &at)
    let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
    for i in 0..<count {
        guard let p = CTFontCreatePathForGlyph(font, glyphs[i], nil) else { continue }
        letters += "<path class=\"l\" style=\"animation-delay:\(n(Double(index) * 0.1))s\" d=\"\(svg(p) { CGPoint(x: left + at[i].x + $0.x, y: top + box.maxY - $0.y) })\"/>\n"
        index += 1
    }
}

// The strands, by the same rule the app uses.
let area = CGSize(width: width - 200, height: 470)
var strands = "", lights = ""
for s in 0..<9 {
    let i = Double(s), spread = i / 8, wave = sin(i * 2.4) * 54
    func q(_ x: Double, _ y: Double) -> String { "\(n(100 + x)) \(n(48 + y))" }
    let d = "M\(q(area.width * 0.72 - 54 + i * 3.4, area.height * 0.60 + 104 + i))C\(q(area.width * 0.56 + wave, area.height * 1.02 + wave * 0.3)) \(q(area.width * (0.18 + 0.3 * spread), area.height * 0.50 + wave * 1.2)) \(q(area.width * (0.01 + 0.40 * spread), area.height * (0.76 + 0.24 * abs(sin(i * 1.9 + 0.6)))))"
    strands += "<path d=\"\(d)\" stroke=\"#F000D8\" stroke-opacity=\".16\" stroke-width=\"14\"/><path d=\"\(d)\" stroke=\"url(#s)\" stroke-width=\"\(s % 3 == 0 ? 4 : 2)\"/>\n"
    if [0, 3, 4, 6].contains(s) { lights += "<path class=\"g\" pathLength=\"100\" style=\"animation-delay:\(n(1 + i * 0.12))s\" d=\"\(d)\"/>\n" }
}

let out = """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(Int(width)) \(Int(height))" role="img" aria-label="Scurry">
<style>
.l{transform-box:fill-box;transform-origin:50% 100%;animation:hop 7s ease-in-out infinite}
.g{fill:none;stroke:#fff;stroke-width:5;stroke-linecap:round;stroke-dasharray:22 200;stroke-dashoffset:24;opacity:0;animation:run 7s ease-in-out infinite}
.m{transform-box:fill-box;transform-origin:50% 50%;animation:dart 7s ease-in-out infinite}
.w{animation:roll 7s cubic-bezier(.2,.7,.3,1) infinite}
.b{transform-box:fill-box;transform-origin:50% 50%;animation:glow 7s ease-in-out infinite}
@keyframes hop{0%,14%{transform:none}18%{transform:translateY(-20px)}23%{transform:translateY(5px)}27%,100%{transform:none}}
@keyframes run{0%{stroke-dashoffset:24;opacity:0}3%{opacity:1}15%{opacity:1}20%,100%{stroke-dashoffset:-100;opacity:0}}
@keyframes dart{0%,14%{transform:none}17%{transform:translate(20px,8px) rotate(6deg)}22%{transform:translate(-58px,-24px) rotate(-13deg)}28%{transform:translate(10px,5px) rotate(3deg)}33%,100%{transform:none}}
@keyframes roll{0%,14%{transform:none}34%,100%{transform:translateY(36px)}}
@keyframes glow{0%,14%,40%,100%{opacity:.75}22%{opacity:1}}
@media (prefers-reduced-motion:reduce){.l,.g,.m,.w,.b{animation:none}}
</style>
<defs>
<radialGradient id="a" cx="1" cy="0" r=".62"><stop stop-color="#F000D8" stop-opacity=".55"/><stop offset="1" stop-color="#F000D8" stop-opacity="0"/></radialGradient>
<radialGradient id="c" cx="0" cy="1" r=".5"><stop stop-color="#F000D8" stop-opacity=".32"/><stop offset="1" stop-color="#F000D8" stop-opacity="0"/></radialGradient>
<radialGradient id="h"><stop offset=".2" stop-color="#F000D8" stop-opacity=".7"/><stop offset="1" stop-color="#F000D8" stop-opacity="0"/></radialGradient>
<linearGradient id="t" gradientUnits="userSpaceOnUse" x1="0" y1="\(n(top))" x2="0" y2="\(n(top + box.height))"><stop stop-color="#fff"/><stop offset="1" stop-color="#E4DCEE"/></linearGradient>
<linearGradient id="s" gradientUnits="userSpaceOnUse" x1="100" y1="0" x2="850" y2="0"><stop stop-color="#F000D8" stop-opacity=".15"/><stop offset=".6" stop-color="#F000D8"/><stop offset="1" stop-color="#fff"/></linearGradient>
<linearGradient id="p" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="#B8B8BA"/></linearGradient>
<linearGradient id="k" x1="0" y1="0" x2="0" y2="1"><stop stop-opacity=".35"/><stop offset=".5" stop-opacity="0"/><stop offset="1" stop-opacity=".35"/></linearGradient>
<clipPath id="r"><rect x="-13" y="-105" width="26" height="60" rx="13"/></clipPath>
<clipPath id="f"><rect width="\(Int(width))" height="\(Int(height))" rx="28"/></clipPath>
</defs>
<g clip-path="url(#f)">
<rect width="100%" height="100%" fill="#35006F"/><rect width="100%" height="100%" fill="url(#a)"/><rect width="100%" height="100%" fill="url(#c)"/>
<g fill="url(#t)">
\(letters)</g>
<g fill="none" stroke-linecap="round">
\(strands)</g>
\(lights)<g transform="translate(\(n(100 + area.width * 0.72)) \(n(48 + area.height * 0.60)))"><g class="m"><g transform="rotate(24)">
<circle class="b" r="170" fill="url(#h)"/>
<rect x="-79" y="-126" width="158" height="272" rx="79" fill="#35006F" fill-opacity=".5"/>
<rect x="-86" y="-32" width="16" height="44" rx="8" fill="#F000D8"/><rect x="-86" y="-32" width="16" height="44" rx="8" fill="url(#k)"/>
<rect x="-86" y="20" width="16" height="44" rx="8" fill="#F000D8"/><rect x="-86" y="20" width="16" height="44" rx="8" fill="url(#k)"/>
<rect x="-80" y="-136" width="160" height="272" rx="80" fill="url(#p)"/>
<path d="M0-136V-26M-80-26Q0-4 80-26" fill="none" stroke="#35006F" stroke-opacity=".22" stroke-width="2"/>
<rect x="-13" y="-105" width="26" height="60" rx="13" fill="#F000D8"/>
<g clip-path="url(#r)"><path class="w" d="\(stride(from: -153, through: -45, by: 12).map { "M-13 \($0)h26" }.joined())" stroke="#fff" stroke-opacity=".6" stroke-width="2"/></g>
<rect x="-13" y="-105" width="26" height="60" rx="13" fill="url(#k)"/>
</g></g></g>
</g>
</svg>
"""
try! out.write(to: URL(fileURLWithPath: "docs/banner.svg"), atomically: true, encoding: .utf8)
let backdrop = "<rect width=\"100%\" height=\"100%\" fill=\"#35006F\"/><rect width=\"100%\" height=\"100%\" fill=\"url(#a)\"/><rect width=\"100%\" height=\"100%\" fill=\"url(#c)\"/>\n"
let hero = out.replacingOccurrences(of: backdrop, with: "").replacingOccurrences(of: "<g clip-path=\"url(#f)\">", with: "<g>")
try! hero.write(to: URL(fileURLWithPath: "site/hero.svg"), atomically: true, encoding: .utf8)
print("Wrote docs/banner.svg, \(out.utf8.count / 1024) KB")
