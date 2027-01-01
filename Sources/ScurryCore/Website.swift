import Foundation

public enum Website {
    /// Only ordinary web addresses, so a shared settings file can't open anything else this way.
    public static func url(_ text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.count <= 2000, !t.contains(where: \.isWhitespace) else { return nil }
        guard let c = URLComponents(string: t.contains("://") ? t : "https://" + t), ["http", "https"].contains(c.scheme?.lowercased()),
              let host = c.host, host.contains(".") || host == "localhost" else { return nil }
        return c.url
    }
}

public enum Typing {
    public static let limit = 2000
    /// Text in the small pieces a key press can carry, never splitting a character. Return and Tab are pressed as keys.
    public enum Piece: Equatable, Sendable { case text(String), key(UInt16) }
    public static func pieces(_ text: String) -> [Piece] {
        var out: [Piece] = [], run = ""
        func flush() { if !run.isEmpty { out.append(.text(run)); run = "" } }
        for c in text.prefix(limit) {
            if c.isNewline { flush(); out.append(.key(36)); continue }
            if c == "\t" { flush(); out.append(.key(48)); continue }
            if run.utf16.count + String(c).utf16.count > 20 { flush() }
            run.append(c)
        }
        flush()
        return out
    }
}
