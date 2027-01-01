import Foundation

/// A version number such as 2.4.0. Missing parts count as zero, so 2.4 is 2.4.0.
public struct AppVersion: Comparable, Sendable, CustomStringConvertible {
    let parts: [Int]
    /// nil for anything but one to four plain numbers, with or without a "v" in front.
    public init?(_ text: String) {
        let pieces = text.drop { $0 == "v" || $0 == "V" }.split(separator: ".", omittingEmptySubsequences: false)
        guard text.count <= 24, (1...4).contains(pieces.count), pieces.allSatisfy({ !$0.isEmpty && $0.allSatisfy { ("0"..."9").contains($0) } }) else { return nil }
        let numbers = pieces.compactMap { Int($0) }
        guard numbers.count == pieces.count else { return nil }
        parts = numbers + Array(repeating: 0, count: 4 - numbers.count)
    }
    public static func < (a: Self, b: Self) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
    public var description: String { (parts[3] == 0 ? Array(parts.prefix(3)) : parts).map(String.init).joined(separator: ".") }
}

public enum Updates {
    /// Once a day is plenty, and GitHub limits how often it can be asked.
    public static let interval: TimeInterval = 86_400

    /// A clock that was set back can't stop the checks for good.
    public static func isDue(last: Date?, now: Date = Date()) -> Bool {
        guard let last else { return true }
        return last > now || now.timeIntervalSince(last) >= interval
    }

    /// The version in GitHub's description of a release. Only the number is used, never a link or any text.
    public static func version(in data: Data) -> AppVersion? {
        struct Release: Decodable { var tag_name: String; var draft: Bool?; var prerelease: Bool? }
        guard data.count <= 1_000_000, let r = try? JSONDecoder().decode(Release.self, from: data), r.draft != true, r.prerelease != true else { return nil }
        return AppVersion(r.tag_name)
    }
}
