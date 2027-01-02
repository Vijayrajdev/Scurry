import CoreGraphics

/// A brightness, volume or other special key, read straight from its event.
/// Turning the event into an `NSEvent` would be the usual way, but for Caps Lock macOS allows that only on the main thread, and stops the app otherwise.
public struct SpecialKey: Equatable, Sendable {
    public let code: Int, isDown: Bool
    /// The type these events have. It has no name in Apple's list.
    public static let eventType: UInt32 = 14
    /// Where the event keeps its kind and its key. Apple doesn't document these, so anything unexpected is left to macOS.
    private static let kind = CGEventField(rawValue: 83)!, data = CGEventField(rawValue: 149)!

    /// nil if it's something else. Any thread.
    public init?(_ event: CGEvent) {
        guard event.type.rawValue == Self.eventType, event.getIntegerValueField(Self.kind) == 8 else { return nil }
        let d = event.getIntegerValueField(Self.data), state = (d >> 8) & 0xFF
        guard state == 0xA || state == 0xB else { return nil }
        code = Int((d >> 16) & 0xFFFF); isDown = state == 0xA
    }
}
