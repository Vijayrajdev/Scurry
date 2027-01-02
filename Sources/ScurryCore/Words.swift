import Foundation

/// A word or sentence in the language someone uses on their Mac. English is the key, so a missing translation still reads well.
public func L(_ text: String.LocalizationValue) -> String { String(localized: text) }
/// For words that are also names in Scurry's settings or code. They're listed in scripts/strings.py, which can't find them by itself.
public func L(key: String) -> String { Bundle.main.localizedString(forKey: key, value: key, table: nil) }

public enum Words {
    /// Tamil and Hindi letters are wider, and reach further below the line.
    public static let areTall = ["ta", "hi"].contains(Bundle.main.preferredLocalizations.first ?? "")
}
