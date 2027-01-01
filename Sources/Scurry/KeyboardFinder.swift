import AppKit
import Carbon.HIToolbox
import ScurryCore

/// Knows which keys to press for a shortcut on the keyboard layout in use now.
final class KeyboardFinder: @unchecked Sendable {
    private let lock = NSLock()
    private var layout: KeyLayout?
    /// The keys Mac apps really accept for shortcuts such as ⌘[ and ⌘+ on this layout.
    private var commandKeys: [Character: KeyStroke] = [:]
    private var observer: NSObjectProtocol?

    /// Create on the main thread, where macOS lets an app ask about keyboard layouts.
    init() {
        MainActor.assumeIsolated { refresh() }
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func stroke(for shortcut: Shortcut) -> KeyStroke? {
        switch shortcut.key {
        case .position(let key): return KeyStroke(keyCode: key, modifiers: shortcut.modifiers)
        case .character(let c):
            return lock.withLock {
                if shortcut.modifiers == KeyModifier.command, let k = commandKeys[c] { return k }
                guard let k = layout?.stroke(for: c) else { return nil }
                return KeyStroke(keyCode: k.keyCode, modifiers: k.modifiers | shortcut.modifiers)
            }
        }
    }

    @MainActor func refresh() {
        // With an input method such as Pinyin, this is the Latin layout underneath it.
        guard let input = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(input, kTISPropertyUnicodeKeyLayoutData) else { return }
        let new = KeyLayout(data: Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data, keyboardType: UInt32(LMGetKbdType()))
        // Layouts without plain bracket keys, such as German and French, get other keys for these shortcuts. macOS picks them,
        // so ask it: offer every key to a menu item that has the shortcut, and note the one it answers to.
        var found: [Character: KeyStroke] = [:]
        for c in ["[", "]", "+", "-", "0"] as [Character] where new.stroke(for: c).map({ $0.modifiers != 0 }) ?? true { found[c] = Self.probe(c) }
        lock.withLock { layout = new; commandKeys = found }
    }

    @MainActor private static func probe(_ character: Character) -> KeyStroke? {
        final class Target: NSObject { var answered = false; @objc func answer(_ sender: Any?) { answered = true } }
        let target = Target(), menu = NSMenu()
        let item = NSMenuItem(title: "", action: #selector(Target.answer(_:)), keyEquivalent: String(character))
        item.keyEquivalentModifierMask = .command
        item.target = target
        menu.addItem(item)
        for extra in [0, KeyModifier.shift, KeyModifier.option, KeyModifier.option | KeyModifier.shift] {
            for key in (0..<UInt16(127)) where !(65...92).contains(key) {
                let k = KeyStroke(keyCode: key, modifiers: KeyModifier.command | extra)
                guard let e = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true) else { continue }
                e.flags = CGEventFlags(rawValue: k.modifiers)
                if let event = NSEvent(cgEvent: e), menu.performKeyEquivalent(with: event), target.answered { return k }
            }
        }
        return nil
    }
}
