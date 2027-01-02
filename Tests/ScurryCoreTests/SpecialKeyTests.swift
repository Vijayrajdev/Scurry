import AppKit
import Testing
@testable import ScurryCore

@Suite struct SpecialKeyTests {
    private func event(_ code: Int, state: Int, subtype: Int16 = 8) -> CGEvent {
        NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: subtype, data1: (code << 16) | (state << 8), data2: -1)!.cgEvent!
    }

    @Test func readsTheKeyAndItsDirection() {
        for code in [0, 1, 2, 3, 7, 16] {
            #expect(SpecialKey(event(code, state: 0xA)).map { [$0.code, $0.isDown ? 1 : 0] } == [code, 1])
            #expect(SpecialKey(event(code, state: 0xB)).map { [$0.code, $0.isDown ? 1 : 0] } == [code, 0])
        }
    }

    @Test func leavesOtherEventsAlone() {
        #expect(SpecialKey(event(2, state: 0xA, subtype: 7)) == nil)
        #expect(SpecialKey(event(2, state: 0)) == nil)
        #expect(SpecialKey(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)!) == nil)
    }

    /// Caps Lock used to stop Scurry, because the keys have a thread of their own.
    @Test func capsLockIsSafeOnAnyThread() async {
        let codes = await withCheckedContinuation { done in
            nonisolated(unsafe) let down = event(4, state: 0xA), up = event(4, state: 0xB)
            Thread { done.resume(returning: [SpecialKey(down)?.code, SpecialKey(up)?.code]) }.start()
        }
        #expect(codes == [4, 4])
    }
}
