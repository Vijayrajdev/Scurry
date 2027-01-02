import Foundation

/// Decides whether a key was tapped or held. It only knows when the key went down and what was used meanwhile.
public struct TapJudge: Sendable {
    /// Slower than this is holding.
    public static let tapTime = 0.2
    private var downAt: Double?, wasUsed = false
    public init() {}
    public mutating func down(at now: Double) { downAt = now; wasUsed = false }
    /// Another key was used with it, so it's doing its held job.
    public mutating func used() { wasUsed = true }
    /// The app changed or the Mac slept: letting go means nothing now.
    public mutating func forget() { downAt = nil }
    /// True if that was a tap.
    public mutating func up(at now: Double) -> Bool {
        defer { downAt = nil }
        guard let downAt, !wasUsed else { return false }
        return now >= downAt && now - downAt <= Self.tapTime
    }
}

public enum LongPress {
    /// How long a shortcut is held before its second action.
    public static let time = 0.4
}

/// A piece of text to put in from a menu.
public struct Snippet: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String, text: String
    public init(name: String, text: String) { self.name = name; self.text = text }
    public var title: String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30)) : t
    }

    /// Words in braces that stand for something.
    public enum Part: String, CaseIterable, Sendable { case date, time, clipboard, cursor; public var mark: String { "{\(rawValue)}" } }
    /// Only asks for the clipboard if the text has it.
    public var usesClipboard: Bool { text.contains(Part.clipboard.mark) }

    /// The text to type, and how many characters to go back afterwards.
    public func filled(date: String, time: String, clipboard: String) -> (text: String, back: Int) {
        // One pass from left to right, so braces inside the clipboard stay as they are.
        var out = "", rest = text[...], cursor: Int?
        while let open = rest.firstIndex(of: "{") {
            out += rest[..<open]
            rest = rest[open...]
            guard let part = Part.allCases.first(where: { rest.hasPrefix($0.mark) }) else { out.append("{"); rest = rest.dropFirst(); continue }
            switch part {
            case .date: out += date
            case .time: out += time
            case .clipboard: out += clipboard
            case .cursor: if cursor == nil { cursor = out.count }
            }
            rest = rest.dropFirst(part.mark.count)
        }
        out += rest
        out = String(out.prefix(Typing.limit))
        return (out, cursor.map { max(out.count - $0, 0) } ?? 0)
    }
}

extension KeyboardConfig {
    /// Everything keys can do, for checking a file.
    var actions: [Action] { (shortcuts + layer + sequences).flatMap { [$0.action, $0.held].compactMap { $0 } } + [tapped].compactMap { $0 } }
}
