import Foundation

/// What a scurry:// link asks for. Any website can open one, so there's nothing here that could lose work, and the input
/// asks before it changes.
public enum LinkCommand: Equatable, Sendable {
    public enum Level: String, Sendable { case brightness, contrast, volume }
    public enum Amount: Equatable, Sendable { case to(Double), by(Double) }
    case level(Level, Amount, display: String?)
    case preset(String)
    case input(DisplayInput, display: String?)
    case follow(Bool?)
    case pause(Bool?)
    case blackout(display: String?)
    case faceLight(display: String?)
    case rescue

    public init?(_ url: URL) {
        guard url.scheme?.lowercased() == "scurry", url.absoluteString.count <= 500, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        // scurry://brightness?level=50 and scurry:brightness?level=50 both work.
        let word = (url.host() ?? parts.path).trimmingCharacters(in: ["/"]).lowercased()
        var q: [String: String] = [:]
        for i in parts.queryItems ?? [] { if let v = i.value, q[i.name.lowercased()] == nil { q[i.name.lowercased()] = v } }
        let display = q["display"].flatMap { $0.isEmpty ? nil : $0 }
        switch word {
        case "brightness", "contrast", "volume":
            guard let level = Level(rawValue: word), let text = q["level"], let amount = Self.amount(text) else { return nil }
            self = .level(level, amount, display: display)
        case "preset":
            guard let name = q["name"], !name.isEmpty else { return nil }
            self = .preset(name)
        case "input":
            guard let i = q["to"].flatMap(Self.input) else { return nil }
            self = .input(i, display: display)
        case "follow": guard let on = Self.switched(q["on"]) else { return nil }; self = .follow(on.value)
        case "pause": guard let on = Self.switched(q["on"]) else { return nil }; self = .pause(on.value)
        case "blackout": self = .blackout(display: display)
        case "facelight": self = .faceLight(display: display)
        case "rescue": self = .rescue
        default: return nil
        }
    }

    /// "50", "50%", "+10" and "-10".
    static func amount(_ t: String) -> Amount? {
        let t = t.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "")
        guard t.count <= 6, t.allSatisfy({ "+-.0123456789".contains($0) }), let n = Double(t), n.isFinite, abs(n) <= 100 else { return nil }
        return "+-".contains(t.first ?? " ") ? .by(n / 100) : .to(n / 100)
    }
    /// Missing means the other way round from now.
    private static func switched(_ t: String?) -> (value: Bool?, Void)? {
        switch t?.lowercased() {
        case nil: (nil, ())
        case "1", "true", "yes", "on": (true, ())
        case "0", "false", "no", "off": (false, ())
        default: nil
        }
    }
    static func input(_ t: String) -> DisplayInput? {
        switch t.lowercased().filter({ $0.isLetter || $0.isNumber }) {
        case "displayport1", "dp1", "displayport", "dp": .displayPort1
        case "displayport2", "dp2": .displayPort2
        case "hdmi1", "hdmi": .hdmi1
        case "hdmi2": .hdmi2
        case "usbc": .usbC
        default: nil
        }
    }

    /// The display someone means: its whole name, or the only one whose name has these words in it.
    public static func match(_ wanted: String, in names: [String]) -> Int? {
        if let i = names.firstIndex(where: { $0.localizedCaseInsensitiveCompare(wanted) == .orderedSame }) { return i }
        let some = names.indices.filter { names[$0].localizedCaseInsensitiveContains(wanted) }
        return some.count == 1 ? some[0] : nil
    }
}
