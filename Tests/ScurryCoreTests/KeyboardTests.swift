import Foundation
import Testing
@testable import ScurryCore

@Suite struct KeyboardTests {
    let pc = KeyboardID(vendor: 14, product: 99), ctrlAlt = KeyModifier.control | KeyModifier.option

    private func map(_ s: [KeySwap]) -> [Key: Key] { Dictionary(uniqueKeysWithValues: s.map { ($0.from, $0.to) }) }

    @Test func everyKeyHasAName() {
        for k in Key.sources.union(Key.targets) { #expect(!k.name.hasPrefix("Key "), "\(k.rawValue)") }
        #expect(Key.at(0)?.name == "A"); #expect(Key.at(6)?.name == "Z"); #expect(Key.at(29)?.name == "0"); #expect(Key.at(111) == .f(12)); #expect(Key.at(79) == .spare); #expect(Key.at(200) == nil)
        #expect(Key.f(12) == Key(0x45)); #expect(Key.f(13) == Key(0x68)); #expect(Key.f(18) == .spare)
    }

    @Test func theMostParticularChangeWins() {
        var k = KeyboardSettings(keyboard: pc, name: "PC"); #expect(k.isEmpty)
        k.swapsAlt = true; #expect(k.all.count == 4); #expect(map(k.all)[.option] == .command)
        k.mediaRow = true; #expect(k.all.count == 14); #expect(map(k.all)[.f(5)] == nil)
        k.swaps = [KeySwap(.f(1), .escape), KeySwap(.option, .option), KeySwap(.capsLock, .escape)]
        #expect(map(k.all)[.f(1)] == .escape); #expect(map(k.all)[.option] == nil); #expect(map(k.all)[.capsLock] == .escape)
        k.layerKey = .capsLock; #expect(map(k.all)[.capsLock] == .spare)
    }

    @Test func aKeyboardCannotLoseWhatItNeeds() {
        #expect(KeySafety.missing(after: []).isEmpty)
        #expect(KeySafety.missing(after: [KeySwap(.returnKey, .nothing)]) == ["Return"])
        #expect(KeySafety.missing(after: [KeySwap(.command, .option)]).isEmpty)
        #expect(KeySafety.missing(after: [KeySwap(.command, .option), KeySwap(.rightCommand, .rightOption)]) == ["Command"])
        #expect(KeySafety.missing(after: [KeySwap(Key(0x04), Key(0x05)), KeySwap(Key(0x05), Key(0x04))]).isEmpty)
        #expect(KeySafety.missing(after: KeyboardSettings.altSwap).isEmpty)
        #expect(!KeySafety.isRisky([KeySwap(.capsLock, .escape)])); #expect(KeySafety.isRisky([KeySwap(.tab, .escape)]))
        #expect(KeySafety.changesPasswords([KeySwap(Key(0x1E), Key(0x1F))])); #expect(!KeySafety.changesPasswords([KeySwap(.capsLock, .escape)]))
    }

    @Test func undoingLeavesOtherAppsChanges() {
        var r = SwapRecord(keyboard: pc)
        let theirs = KeySwap(.menu, .rightCommand), old = KeySwap(.capsLock, .control), mine = KeySwap(.capsLock, .escape)
        let first = r.list(wanted: [mine], current: [theirs, old])
        #expect(Set(first) == [theirs, mine]); #expect(r.replaced == [old])
        // Asking twice changes nothing, and survives being saved.
        r = try! JSONDecoder().decode(SwapRecord.self, from: JSONEncoder().encode(r))
        #expect(Set(r.list(wanted: [mine], current: first)) == [theirs, mine]); #expect(r.replaced == [old])
        #expect(Set(r.list(wanted: [], current: first)) == [theirs, old]); #expect(r.ours.isEmpty)
        // Another app took the key over since: that stays.
        var q = SwapRecord(keyboard: pc); _ = q.list(wanted: [mine], current: [])
        let later = KeySwap(.capsLock, .delete); #expect(q.list(wanted: [], current: [later]) == [later])
    }

    @Test func nothingChangesUntilAsked() {
        var c = KeyboardConfig(); #expect(c.swaps(for: pc).isEmpty); #expect(c.active(in: nil).isEmpty); #expect(!c.usesLayer)
        c[pc, "PC"].swapsAlt = true; #expect(c.swaps(for: pc).count == 4); #expect(c.swaps(for: .builtIn).isEmpty)
        c.isOn = false; #expect(c.swaps(for: pc).isEmpty); #expect(c.layerShortcuts.isEmpty); c.isOn = true
        c[pc, "PC"].swapsAlt = false; #expect(c.keyboards.isEmpty)
        #expect(KeyboardID(vendor: 1, product: 2, isBuiltIn: true) == .builtIn)
    }

    @Test func shortcutsForOneAppComeFirst() {
        var c = KeyboardConfig(); let combo = KeyCombo(keyCode: 1, modifiers: ctrlAlt, label: "⌃⌥S")
        let all = KeyShortcut(combo, .system(.playPause)), own = KeyShortcut(combo, .system(.screenshot), bundleID: "a.b")
        c.shortcuts = [own, all]
        #expect(c.active(in: nil).map(\.id) == [all.id]); #expect(c.active(in: "a.b").map(\.id) == [own.id]); #expect(c.active(in: "x").map(\.id) == [all.id])
        // Leaving a key alone in one app gives it back there.
        c.shortcuts[0].action = .passThrough; #expect(c.active(in: "a.b").isEmpty)
    }

    @Test func homeAndEndStayInTerminals() {
        var c = KeyboardConfig(); c.lineKeys = true
        #expect(c.active(in: "com.apple.TextEdit").count == 4); #expect(c.active(in: "com.apple.Terminal").isEmpty)
        let select = c.active(in: nil).first { $0.combo.keyCode == 115 && $0.combo.modifiers == KeyModifier.shift }
        guard case .key(let k)? = select?.action else { Issue.record("no shortcut"); return }
        #expect(k.keyCode == 123); #expect(k.modifiers == KeyModifier.command | KeyModifier.shift)
    }

    @Test func conflictsAreExplained() {
        var c = KeyboardConfig(); let s = KeyShortcut(KeyCombo(keyCode: 8, modifiers: ctrlAlt, label: "⌃⌥C"), .snap(.center)); c.shortcuts = [s]
        #expect(c.conflict(s) == nil); #expect(c.conflict(KeyShortcut(s.combo, .system(.playPause))) == .taken); #expect(c.conflict(KeyShortcut(s.combo, .system(.playPause), bundleID: "a")) == nil)
        #expect(c.conflict(KeyShortcut(KeyCombo(keyCode: 0, modifiers: KeyModifier.shift, label: "⇧A"), .system(.playPause))) == .needsModifier)
        #expect(c.conflict(KeyShortcut(KeyCombo(keyCode: 96, modifiers: 0, label: "F5"), .system(.playPause))) == nil)
        let loop = KeyCombo(keyCode: 0, modifiers: KeyModifier.command, label: "⌘A"); #expect(c.conflict(KeyShortcut(loop, .key(loop))) == .pressesItself)
        #expect(KeyboardConfig.windowSet.allSatisfy { KeyboardConfig().conflict($0) == nil }); #expect(Set(KeyboardConfig.windowSet.map(\.combo.plain)).count == KeyboardConfig.windowSet.count)
    }

    @Test func theLayerKeepsModifiersForArrows() {
        var c = KeyboardConfig(); #expect(c.layerShortcuts.count == 24)
        c.layer = [KeyShortcut(KeyCombo(keyCode: 4, modifiers: 0, label: "H"), .system(.playPause))]
        #expect(c.layerShortcuts.count == 24); #expect(c.layerShortcuts.contains { $0.combo.keyCode == 4 && $0.action == .system(.playPause) })
        c.layerArrows = false; #expect(c.layerShortcuts.count == 1)
    }

    @Test func importedFilesAreMadeSafe() {
        var c = KeyboardConfig(), k = KeyboardSettings(keyboard: pc, name: "PC"); k.swaps = [KeySwap(.returnKey, .nothing)]; k.layerKey = Key(0x04)
        let copy = KeyboardSettings(keyboard: pc, name: "Again"); c.keyboards = [k, copy]
        c.shortcuts = [KeyShortcut(KeyCombo(keyCode: 0, modifiers: 0, label: "A"), .system(.playPause))] + (0..<300).map { KeyShortcut(KeyCombo(keyCode: UInt16($0 % 50), modifiers: ctrlAlt, label: ""), .system(.playPause)) }
        let s = c.sanitized()
        #expect(s.keyboards.count == 1); #expect(s.keyboards[0].swaps.isEmpty); #expect(s.keyboards[0].layerKey == nil); #expect(s.shortcuts.count == KeyboardConfig.limit); #expect(s.shortcuts.allSatisfy { $0.combo.canBeShortcut })
        #expect(s.sanitized() == s)
    }

    @Test func settingsFilesKeepKeyboards() throws {
        var a = AppConfig(); a.keyboard[pc, "PC"].layerKey = .capsLock; a.keyboard.holdToQuit = true; a.keyboard.shortcuts = KeyboardConfig.windowSet
        let b = try SettingsFile.read(JSONEncoder().encode(a)); #expect(b.keyboard == a.keyboard); #expect(b.differences(from: AppConfig()).contains(.keyboard))
        // Files from before 3.0 have no keyboard part.
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(AppConfig())) as! [String: Any]; old["keyboard"] = nil
        #expect(try SettingsFile.read(JSONSerialization.data(withJSONObject: old)).keyboard == KeyboardConfig())
    }
}
