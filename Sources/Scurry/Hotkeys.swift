import AppKit
import Carbon.HIToolbox
import ScurryCore

/// Shortcuts that macOS watches for. It tells Scurry only when one of these is pressed or let go, never about other keys.
@MainActor final class Hotkeys {
    static let shared = Hotkeys()
    /// True when pressed, false when let go.
    typealias Handler = @MainActor (Bool) -> Void
    private var handlers: [UInt32: (ref: EventHotKeyRef, run: Handler)] = [:]
    private var next: UInt32 = 1, isListening = false
    private static let signature: OSType = 0x53435259

    /// nil if macOS or another app already has it.
    func add(_ stroke: KeyStroke, _ run: @escaping Handler) -> UInt32? {
        listen()
        var ref: EventHotKeyRef?
        let id = next
        guard RegisterEventHotKey(UInt32(stroke.keyCode), Self.carbon(stroke.modifiers), EventHotKeyID(signature: Self.signature, id: id), GetApplicationEventTarget(), 0, &ref) == noErr, let ref else { return nil }
        next &+= 1
        handlers[id] = (ref, run)
        return id
    }
    func remove(_ id: UInt32) { if let h = handlers.removeValue(forKey: id) { UnregisterEventHotKey(h.ref) } }

    private func listen() {
        guard !isListening else { return }
        isListening = true
        var kinds = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)), EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr, id.signature == Hotkeys.signature else { return OSStatus(eventNotHandledErr) }
            let isDown = GetEventKind(event) == UInt32(kEventHotKeyPressed), number = id.id
            MainActor.assumeIsolated { Hotkeys.shared.handlers[number]?.run(isDown) }
            return noErr
        }, 2, &kinds, nil, nil)
    }

    private static func carbon(_ flags: UInt64) -> UInt32 {
        [(KeyModifier.command, cmdKey), (KeyModifier.shift, shiftKey), (KeyModifier.option, optionKey), (KeyModifier.control, controlKey)].reduce(0) { flags & $1.0 != 0 ? $0 | UInt32($1.1) : $0 }
    }

    /// Shortcuts that are turned on in System Settings.
    static func system() -> Set<KeyStroke> {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let all = list?.takeRetainedValue() as? [[String: Any]] else { return [] }
        let pairs: [(Int, UInt64)] = [(cmdKey, KeyModifier.command), (shiftKey, KeyModifier.shift), (optionKey, KeyModifier.option), (controlKey, KeyModifier.control)]
        return Set(all.compactMap { d in
            guard d[kHISymbolicHotKeyEnabled as String] as? Bool == true, let code = d[kHISymbolicHotKeyCode as String] as? Int, let m = d[kHISymbolicHotKeyModifiers as String] as? Int, (0..<128).contains(code) else { return nil }
            return KeyStroke(keyCode: UInt16(code), modifiers: pairs.reduce(0) { m & $1.0 != 0 ? $0 | $1.1 : $0 })
        })
    }
}

/// One shortcut that works everywhere, to bring every screen back.
@MainActor final class RescueKey {
    static let title = "⌃⌥⌘0"
    private var id: UInt32?
    private let action: @MainActor () -> Void
    init(_ action: @escaping @MainActor () -> Void) { self.action = action }
    func set(_ on: Bool) {
        if on, id == nil { id = Hotkeys.shared.add(KeyStroke(keyCode: UInt16(kVK_ANSI_0), modifiers: KeyModifier.control | KeyModifier.option | KeyModifier.command)) { [action] in if $0 { action() } } }
        else if !on, let i = id { Hotkeys.shared.remove(i); id = nil }
    }
}
