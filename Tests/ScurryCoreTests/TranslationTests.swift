import Foundation
import Testing

/// A translation that fills in the wrong kind of value would crash, so every one has to fit its English sentence.
@Suite struct TranslationTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Resources")
    static let languages = ["de", "es", "fr", "hi", "ja", "ta", "zh-Hans"]
    static func lines(_ l: String) throws -> [String: String] {
        let d = try Data(contentsOf: root.appending(path: "\(l).lproj/Localizable.strings"))
        return try #require(try PropertyListSerialization.propertyList(from: d, format: nil) as? [String: String])
    }
    static func places(_ s: String) -> [Int: String] {
        var found: [Int: String] = [:], at = 0
        for m in s.matches(of: #/%(?:(\d+)\$)?(@|lld|u)/#) { at += 1; found[m.1.flatMap { Int($0) } ?? at] = String(m.2) }
        return found
    }

    @Test(arguments: languages) func everyTranslationFits(_ l: String) throws {
        for (english, other) in try Self.lines(l) {
            #expect(Self.places(english) == Self.places(other), "\(l): \(english)")
            #expect(!other.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(l): \(english)")
        }
    }
    @Test func everyLanguageHasTheSameLines() throws {
        let first = Set(try Self.lines("de").keys)
        #expect(first.count > 1000)
        for l in Self.languages { #expect(Set(try Self.lines(l).keys) == first, "\(l)") }
    }
}
