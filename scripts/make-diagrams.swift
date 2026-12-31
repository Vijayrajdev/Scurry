// Draws docs/architecture.svg and docs/contributing.svg. Run: swift scripts/make-diagrams.swift
// Letters are outlines, so it looks the same on computers without Apple's fonts.
import AppKit

let width = 1280.0
func n(_ v: Double) -> String { String(format: "%.1f", v) }

func text(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ weight: NSFont.Weight = .medium, poster: Bool = false, centred: Bool = false, opacity: Double = 1) -> String {
    let font = poster ? NSFont.systemFont(ofSize: size, weight: .black, width: .compressed) : NSFont.systemFont(ofSize: size, weight: weight)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font]))
    let left = centred ? x - CTLineGetTypographicBounds(line, nil, nil, nil) / 2 : x
    var d = ""
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let count = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: count), at = [CGPoint](repeating: .zero, count: count)
        CTRunGetGlyphs(run, CFRange(), &glyphs); CTRunGetPositions(run, CFRange(), &at)
        let f = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
        for i in 0..<count {
            CTFontCreatePathForGlyph(f, glyphs[i], nil)?.applyWithBlock { e in
                let p = e.pointee.points
                func q(_ k: Int) -> String { "\(n(left + at[i].x + p[k].x)) \(n(y - p[k].y))" }
                switch e.pointee.type {
                case .moveToPoint: d += "M\(q(0))"
                case .addLineToPoint: d += "L\(q(0))"
                case .addQuadCurveToPoint: d += "Q\(q(0)) \(q(1))"
                case .addCurveToPoint: d += "C\(q(0)) \(q(1)) \(q(2))"
                case .closeSubpath: d += "Z"
                @unknown default: break
                }
            }
        }
    }
    return "<path fill=\"#fff\" fill-opacity=\"\(opacity)\" d=\"\(d)\"/>\n"
}

func card(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ title: String, _ lines: [String], accent: Bool = false) -> String {
    var s = "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(w))\" height=\"\(n(h))\" rx=\"20\" fill=\"\(accent ? "#F000D8" : "#fff")\" fill-opacity=\"\(accent ? 1 : 0.09)\" stroke=\"#fff\" stroke-opacity=\"\(accent ? 0.5 : 0.2)\" stroke-width=\"1.5\"/>\n"
    let top = y + (h - (27 + Double(lines.count) * 24)) / 2 + 21
    s += text(title, x + w / 2, top, 22, .bold, centred: true)
    for (i, l) in lines.enumerated() { s += text(l, x + w / 2, top + 29 + Double(i) * 24, 17, centred: true, opacity: accent ? 1 : 0.82) }
    return s
}

/// A connector with a light that travels along it.
func link(_ d: String, _ delay: Double) -> String {
    "<path d=\"\(d)\" fill=\"none\" stroke=\"#F000D8\" stroke-width=\"3\" marker-end=\"url(#e)\"/><path class=\"g\" pathLength=\"100\" style=\"animation-delay:\(n(delay))s\" d=\"\(d)\"/>\n"
}

let architecture = text("HOW IT WORKS", 60, 118, 88, poster: true)
    // Scurry itself
    + "<rect x=\"316\" y=\"160\" width=\"648\" height=\"420\" rx=\"32\" fill=\"#1E0045\" fill-opacity=\".55\" stroke=\"#F000D8\" stroke-opacity=\".7\" stroke-width=\"2\"/>\n"
    + text("SCURRY", 346, 214, 40, poster: true) + text("runs only on your Mac", 474, 212, 17, opacity: 0.82)
    + link("M260 320H338", 0) + link("M566 306C604 306 600 281 632 281", 0.7) + link("M566 334C604 334 600 379 632 379", 0.7)
    + link("M930 281C988 281 966 306 1012 306", 1.4) + link("M930 379C988 379 966 334 1012 334", 1.4)
    + card(60, 250, 200, 140, "Your mouse", ["Wheel and", "extra buttons"])
    + card(346, 250, 220, 140, "Reads input", ["Only the wheel and", "extra buttons"], accent: true)
    + card(640, 240, 290, 82, "Smooth scrolling", ["Paced to your display"])
    + card(640, 338, 290, 82, "Buttons and gestures", ["Shortcuts, snapping, macros"])
    + card(1020, 250, 200, 140, "Your apps", ["Safari, Finder", "and the rest"])
    + "<path d=\"M346 445H934\" stroke=\"#fff\" stroke-opacity=\".16\" stroke-width=\"1.5\"/>\n"
    + card(346, 468, 284, 82, "Your settings", ["Saved on this Mac"])
    + card(646, 468, 284, 82, "Your approval", ["Checked about once an hour"])
    + text("Your trackpad", 60, 500, 19, .bold) + text("isn't changed", 60, 526, 17, opacity: 0.82)
    + text("Private", 1020, 500, 19, .bold) + text("Your clicks and typing", 1020, 526, 17, opacity: 0.82) + text("never leave your Mac", 1020, 550, 17, opacity: 0.82)

func save(_ body: String, height: Double, label: String, to file: String) {
let out = """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(Int(width)) \(Int(height))" role="img" aria-label="\(label)">
<style>
.g{fill:none;stroke:#fff;stroke-width:4;stroke-linecap:round;stroke-dasharray:26 200;stroke-dashoffset:28;opacity:0;animation:run 5s ease-in-out infinite}
@keyframes run{0%{stroke-dashoffset:28;opacity:0}3%{opacity:1}14%{opacity:1}18%,100%{stroke-dashoffset:-100;opacity:0}}
@media (prefers-reduced-motion:reduce){.g{animation:none}}
</style>
<defs>
<radialGradient id="a" cx="1" cy="0" r=".62"><stop stop-color="#F000D8" stop-opacity=".5"/><stop offset="1" stop-color="#F000D8" stop-opacity="0"/></radialGradient>
<radialGradient id="c" cx="0" cy="1" r=".5"><stop stop-color="#F000D8" stop-opacity=".3"/><stop offset="1" stop-color="#F000D8" stop-opacity="0"/></radialGradient>
<marker id="e" viewBox="0 0 10 10" refX="5" refY="5" markerWidth="15" markerHeight="15" markerUnits="userSpaceOnUse" orient="auto"><path d="M0 0L10 5L0 10Z" fill="#F000D8"/></marker>
<clipPath id="f"><rect width="\(Int(width))" height="\(Int(height))" rx="28"/></clipPath>
</defs>
<g clip-path="url(#f)">
<rect width="100%" height="100%" fill="#35006F"/><rect width="100%" height="100%" fill="url(#a)"/><rect width="100%" height="100%" fill="url(#c)"/>
\(body)</g>
</svg>
"""
try! out.write(to: URL(fileURLWithPath: file), atomically: true, encoding: .utf8)
print("Wrote \(file), \(out.utf8.count / 1024) KB")
}

let steps = [("1. Pick", ["An open issue,", "or suggest an idea"]), ("2. Change", ["On your own fork", "and branch"]), ("3. Check", ["Run the tests and", "try it with a mouse"]), ("4. Send", ["Open a pull request", "that says why"])]
var contributing = text("HELP SCURRY RUN", 60, 128, 98, poster: true)
for (i, s) in steps.enumerated() {
    let x = 60 + Double(i) * 300
    if i > 0 { contributing += link("M\(n(x - 40)) 260H\(n(x - 8))", Double(i) * 0.7) }
    contributing += card(x, 180, 260, 160, s.0, s.1, accent: i == 0)
}
save(architecture, height: 640, label: "How Scurry works", to: "docs/architecture.svg")
save(contributing, height: 400, label: "How to contribute", to: "docs/contributing.svg")
