// Draws the charts docs/architecture and docs/contributing, without a background, and the header of every document, docs/header-*.
// Each has a dark and a light file, for GitHub's two themes.
// Run: swift scripts/make-diagrams.swift
// Letters are outlines, so it looks the same on computers without Apple's fonts.
import AppKit

let width = 1280.0, pink = "#F000D8"
/// The colour of words and outlines: white on a dark page, purple on a light one.
var ink = "#fff"
func n(_ v: Double) -> String { let s = String(format: "%.1f", v); return s.hasSuffix(".0") ? String(s.dropLast(2)) : s }

/// Each letter is drawn once and then reused.
var letters: [String: (id: String, path: String)] = [:]

func text(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ weight: NSFont.Weight = .medium, poster: Bool = false, centred: Bool = false, opacity: Double = 1) -> String {
    let font = poster ? NSFont.systemFont(ofSize: size, weight: .black, width: .compressed) : NSFont.systemFont(ofSize: size, weight: weight)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font]))
    let left = centred ? x - CTLineGetTypographicBounds(line, nil, nil, nil) / 2 : x
    var uses = ""
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let count = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: count), at = [CGPoint](repeating: .zero, count: count)
        CTRunGetGlyphs(run, CFRange(), &glyphs); CTRunGetPositions(run, CFRange(), &at)
        let f = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
        for i in 0..<count {
            let key = "\(size) \(weight.rawValue) \(poster) \(glyphs[i])"
            if letters[key] == nil {
                var d = ""
                CTFontCreatePathForGlyph(f, glyphs[i], nil)?.applyWithBlock { e in
                    let p = e.pointee.points
                    func q(_ k: Int) -> String { "\(n(p[k].x)) \(n(-p[k].y))" }
                    switch e.pointee.type {
                    case .moveToPoint: d += "M\(q(0))"
                    case .addLineToPoint: d += "L\(q(0))"
                    case .addQuadCurveToPoint: d += "Q\(q(0)) \(q(1))"
                    case .addCurveToPoint: d += "C\(q(0)) \(q(1)) \(q(2))"
                    case .closeSubpath: d += "Z"
                    @unknown default: break
                    }
                }
                letters[key] = ("l\(letters.count)", d)
            }
            if letters[key]!.path.isEmpty { continue }
            uses += "<use href=\"#\(letters[key]!.id)\" x=\"\(n(left + at[i].x))\" y=\"\(n(y))\"/>"
        }
    }
    return "<g fill=\"\(ink)\"\(opacity < 1 ? " fill-opacity=\"\(opacity)\"" : "")>\(uses)</g>\n"
}

/// A panel with a title. It lights up `after` so many seconds.
func card(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ title: String, _ lines: [String], size: Double = 21, after: Double) -> String {
    let box = "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(w))\" height=\"\(n(h))\" rx=\"18\""
    let top = y + (h - (size + 5 + Double(lines.count) * 23)) / 2 + size - 1
    var s = "\(box) fill=\"\(ink)\" fill-opacity=\".09\" stroke=\"\(ink)\" stroke-opacity=\".22\" stroke-width=\"1.5\"/>"
        + "\(box) class=\"lit\" style=\"animation-delay:\(n(after))s\"/>\n"
    s += text(title, x + w / 2, top, size, .bold, centred: true)
    for (i, l) in lines.enumerated() { s += text(l, x + w / 2, top + 27 + Double(i) * 23, 17, centred: true, opacity: 0.84) }
    return s
}

/// A question, in a diamond.
func choice(_ x: Double, _ y: Double, _ lines: [String], after: Double) -> String {
    let d = "<path d=\"M\(n(x - 125)) \(n(y))L\(n(x)) \(n(y - 66))L\(n(x + 125)) \(n(y))L\(n(x)) \(n(y + 66))Z\" stroke-linejoin=\"round\""
    var s = "\(d) fill=\"\(pink)\" fill-opacity=\".2\" stroke=\"\(pink)\" stroke-width=\"2\"/>\(d) class=\"lit\" style=\"animation-delay:\(n(after))s\"/>\n"
    for (i, l) in lines.enumerated() { s += text(l, x, y + 6 - Double(lines.count - 1) * 11 + Double(i) * 22, 18, .semibold, centred: true) }
    return s
}

/// A connector that flows towards its arrow.
func link(_ d: String) -> String { "<path d=\"\(d)\" class=\"flow\" marker-end=\"url(#e)\"/>\n" }

func label(_ s: String, _ x: Double, _ y: Double) -> String { text(s, x, y, 16, .semibold) }

func group(_ y: Double, _ h: Double, _ title: String, _ note: String = "", main: Bool = false) -> String {
    "<rect x=\"40\" y=\"\(n(y))\" width=\"1200\" height=\"\(n(h))\" rx=\"30\" fill=\"\(main ? pink : ink)\" fill-opacity=\"\(main ? 0.08 : 0.04)\" stroke=\"\(main ? pink : ink)\" stroke-opacity=\"\(main ? 0.8 : 0.25)\" stroke-width=\"\(main ? 2 : 1.5)\"/>\n"
        + text(title, width / 2 - (note.isEmpty ? 0 : 50), y + 46, 34, poster: true, centred: true) + (note.isEmpty ? "" : text(note, width / 2 + 9, y + 44, 17, opacity: 0.84))
}

func save(_ body: String, height: Double, label: String, to file: String) {
let used = letters.values.filter { body.contains("\"#\($0.id)\"") && !$0.path.isEmpty }.sorted { $0.id < $1.id }.map { "<path id=\"\($0.id)\" d=\"\($0.path)\"/>" }.joined()
let out = """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(Int(width)) \(Int(height))" role="img" aria-label="\(label)">
<style>
.flow{fill:none;stroke:#F000D8;stroke-width:3;stroke-dasharray:9 7;animation:flow .9s linear infinite}
.lit{fill:#F000D8;fill-opacity:.3;stroke:#F000D8;stroke-width:3;opacity:0;animation:lit 7s ease-in-out infinite}
@keyframes flow{to{stroke-dashoffset:-32}}
@keyframes lit{0%{opacity:0}7%{opacity:1}24%,100%{opacity:0}}
@media (prefers-reduced-motion:reduce){.flow,.lit{animation:none}.flow{stroke-dasharray:none}}
</style>
<defs>
<marker id="e" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="15" markerHeight="15" markerUnits="userSpaceOnUse" orient="auto"><path d="M0 0L10 5L0 10Z" fill="#F000D8"/></marker>
\(used)
</defs>
\(body)
</svg>
"""
try! out.write(to: URL(fileURLWithPath: file), atomically: true, encoding: .utf8)
print("Wrote \(file), \(out.utf8.count / 1024) KB")
}

/// The app's icon, small enough to sit inside each header.
let icon: String = {
    let size = 176, image = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: "site/icon.png")))!.cgImage!
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high; c.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.base64EncodedString()
}()

/// The top of a document: its name on the app's own colours, which drift slowly.
func header(_ title: String, _ line: String, dark: Bool, to file: String) {
    let words = text(title, 76, 142, 104, poster: true) + text(line, 80, 190, 25, .medium, opacity: 0.88)
    let used = letters.values.filter { words.contains("\"#\($0.id)\"") && !$0.path.isEmpty }.sorted { $0.id < $1.id }.map { "<path id=\"\($0.id)\" d=\"\($0.path)\"/>" }.joined()
    let out = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1280 250" role="img" aria-label="\(title)">
    <style>.a,.b{animation:drift 14s ease-in-out infinite alternate}.b{animation-direction:alternate-reverse}@keyframes drift{from{transform:translateX(-50px)}to{transform:translateX(50px)}}@media (prefers-reduced-motion:reduce){.a,.b{animation:none}}</style>
    <defs>
    <radialGradient id="g"><stop stop-color="#F000D8" stop-opacity="\(dark ? 0.62 : 0.3)"/><stop offset="1" stop-color="#F000D8" stop-opacity="0"/></radialGradient>
    <radialGradient id="h"><stop stop-color="\(dark ? "#F000D8" : "#8C05DB")" stop-opacity="\(dark ? 0.4 : 0.2)"/><stop offset="1" stop-color="\(dark ? "#F000D8" : "#8C05DB")" stop-opacity="0"/></radialGradient>
    <clipPath id="c"><rect width="1280" height="250" rx="36"/></clipPath>
    \(used)
    </defs>
    <g clip-path="url(#c)"><rect width="1280" height="250" fill="\(dark ? "#35006F" : "#fff")"/><ellipse class="a" cx="1180" cy="0" rx="640" ry="330" fill="url(#g)"/><ellipse class="b" cx="60" cy="260" rx="470" ry="230" fill="url(#h)"/></g>
    <rect x="1" y="1" width="1278" height="248" rx="35" fill="none" stroke="\(dark ? "#fff" : "#35006F")" stroke-opacity="\(dark ? 0.16 : 0.18)" stroke-width="2"/>
    <image href="data:image/png;base64,\(icon)" x="1046" y="45" width="160" height="160"/>
    \(words)</svg>
    """
    try! out.write(to: URL(fileURLWithPath: file), atomically: true, encoding: .utf8)
    print("Wrote \(file), \(out.utf8.count / 1024) KB")
}

for (theme, colour) in [("dark", "#fff"), ("light", "#35006F")] {
ink = colour
// MARK: How it works. Four columns, read from top to bottom.

let w = 250.0, h = 86.0, two = 545.0
let col = [72.0, 367, 662, 957], mid = [197.0, 492, 787, 1082]
var chart = ""

chart += text("HOW IT WORKS", width / 2, 112, 88, poster: true, centred: true)

chart += group(150, 172, "WHAT YOU USE")
chart += group(372, 494, "SCURRY", "on your Mac", main: true)
chart += group(930, 172, "WHAT CHANGES")
chart += group(1152, 412, "BEHIND THE SCENES")

// What you use
for (i, c) in [("Mouse wheel", "Up, down and sideways"), ("Extra buttons", "Click, hold and drag"), ("Keys and trackpad", "Your shortcuts and gestures"), ("Sliders", "In the app and menu bar")].enumerated() {
    chart += card(col[i], 212, w, h, c.0, [c.1], after: 0)
    chart += link("M\(n(mid[i])) 298V434")
}
// Scurry
chart += card(col[0], 434, two, h, "Input engine", ["Hears only the wheel and extra buttons"], after: 0.7)
chart += card(col[2], 434, w, h, "Shortcuts", ["Only what you choose"], after: 0.7)
chart += card(col[3], 434, w, h, "Display controls", ["Each monitor's own levels"], after: 2.1)
chart += link("M197 520V566") + link("M492 520V566") + link("M787 520V589") + link("M1082 520V566")
chart += choice(197, 632, ["Smooth", "scrolling on?"], after: 1.4)
chart += choice(492, 632, ["Is an action", "set for it?"], after: 1.4)
chart += card(col[2], 589, w, h, "Action runner", ["One at a time, in order"], after: 2.1)
chart += choice(1082, 632, ["Can the monitor", "do it itself?"], after: 2.8)
chart += link("M197 698V748") + label("Yes", 209, 729)
chart += link("M617 632H662") + label("Yes", 624, 620)
// Neither: the event goes on to the app as it came.
chart += "<path d=\"M322 632H344.5M367 632H344.5\" class=\"flow\"/>\n" + link("M344.5 632V992") + label("No", 318, 612)
chart += label("Passed on", 356, 712) + label("to the app", 356, 733)
// The runner's other way: brightness, contrast and volume.
chart += link("M912 612H934.5V477H957") + label("Levels", 880, 562)
chart += link("M787 675V716H492V748") + label("Everything else", 580, 706)
chart += link("M1082 698V748") + label("Yes", 1094, 729)
chart += link("M957 632H934.5V716H820V748") + label("No", 906, 706)
chart += card(col[0], 748, w, h, "Smooth scroller", ["Paced to your display"], after: 2.1)
chart += card(col[1], 748, w, h, "Windows and macros", ["Snap, type, open, switch"], after: 2.8)
chart += card(col[2], 748, w, h, "Dimmer", ["Darkens the picture"], after: 3.5)
chart += card(col[3], 748, w, h, "Monitor link", ["Through its own cable"], after: 3.5)
// What changes
for x in mid { chart += link("M\(n(x)) 834V992") }
chart += card(col[0], 992, two, h, "Your apps", ["Each one can have its own settings"], after: 3.5)
chart += card(col[2], 992, two, h, "Your displays", ["Brightness, contrast and volume, together or one at a time"], after: 4.2)
// Behind the scenes, from left to right
let chains = [
    [("Your settings", "Saved on this Mac"), ("Key layouts", "One for each keyboard"), ("macOS", "Changes the keys itself"), ("Your typing", "Scurry doesn't see it")],
    [("Update check", "Once a day"), ("GitHub", "Only asked for a version"), ("New version?", "Scurry shows a note"), ("You decide", "Installs when you click")],
]
for (r, chain) in chains.enumerated() {
    let y = 1214 + Double(r) * 110
    for (i, c) in chain.enumerated() {
        if i > 0 { chart += link("M\(n(col[i - 1] + w)) \(n(y + h / 2))H\(n(col[i]))") }
        chart += card(col[i], y, w, h, c.0, [c.1], after: Double(i) * 0.7)
    }
}
chart += card(col[0], 1434, w, h, "Left and right click", ["Scurry ignores them"], after: 0)
chart += link("M322 1477H957") + text("Stay as they are", 639.5, 1463, 16, .semibold, centred: true)
chart += card(col[3], 1434, w, h, "Your apps", ["As without Scurry"], after: 2.1)

// MARK: How to contribute

var help = text("HELP SCURRY RUN", width / 2, 112, 88, poster: true, centred: true)
help += group(150, 172, "WHAT BRINGS YOU HERE")
help += group(600, 252, "MAKE YOUR CHANGE", main: true)
help += group(910, 252, "SEND IT")
help += card(col[0], 212, w, h, "You found a bug", ["Something went wrong"], after: 0)
help += card(col[1], 212, w, h, "You have an idea", ["Something's missing"], after: 0)
help += card(col[2], 212, two, h, "You want to change the code", ["A fix, a feature or clearer words"], after: 0)
help += link("M197 298V434") + link("M492 298V434") + link("M934.5 298V411")
help += card(col[0], 434, two, h, "Open an issue", ["Say what happened, or what you'd like"], after: 0.7)
help += choice(934.5, 477, ["Is it a", "small fix?"], after: 0.7)
help += link("M809.5 477H617") + label("No, let's agree on it first", 622, 465)
help += link("M344.5 520V575H197V690") + label("Agreed", 356, 552)
help += "<path d=\"M934.5 543V575H344.5\" class=\"flow\"/>\n" + label("Yes", 946, 564)
help += card(col[0], 690, w, h, "Fork and branch", ["Your own copy"], after: 1.4) + link("M322 733H367")
help += card(col[1], 690, w, h, "Make the change", ["One thing at a time"], after: 2.1) + link("M617 733H662")
help += choice(787, 733, ["Do the", "tests pass?"], after: 2.8) + link("M912 733H957") + label("Yes", 919, 721)
help += card(col[3], 690, w, h, "Try it on your Mac", ["Build it and open it"], after: 3.5)
help += link("M787 799V822H492V776") + label("No", 628, 812)
help += link("M1082 776V881H197V1000")
help += card(col[0], 1000, w, h, "Pull request", ["What changed and why"], after: 4.2) + link("M322 1043H367")
help += card(col[1], 1000, w, h, "GitHub checks it", ["Runs tests, builds the app"], after: 4.9) + link("M617 1043H662")
help += choice(787, 1043, ["Is it", "ready?"], after: 5.6) + link("M912 1043H957") + label("Yes", 919, 1031)
help += card(col[3], 1000, w, h, "Part of Scurry", ["In a coming release"], after: 6.3)
help += link("M787 1109V1132H197V1086") + label("Not yet, so push another change", 390, 1122)
save(chart, height: 1590, label: "How Scurry works", to: "docs/architecture-\(theme).svg")
save(help, height: 1190, label: "How to contribute", to: "docs/contributing-\(theme).svg")
for (file, title, line) in [("changelog", "CHANGELOG", "What's new in each version"), ("security", "SECURITY", "How Scurry stays safe, and how to report a problem"), ("contribute", "CONTRIBUTING", "Ideas, bug reports and code are all welcome"),
                            ("roadmap", "ROADMAP", "What might come next, and what won't"), ("tested", "TESTED WITH", "The Macs, mice, monitors and keyboards people have tried"), ("owner", "FOR THE OWNER", "Building Scurry and releasing a new version")] {
    header(title, line, dark: theme == "dark", to: "docs/header-\(file)-\(theme).svg")
}
}
