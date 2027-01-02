import ColorSync
import CoreGraphics
import ColorSync
import Foundation
import ScurryCore
import os

/// Moves between Spaces with the hand, by sending what a trackpad's swipe sends. Apple doesn't document it, so afterwards
/// this looks whether the Space really changed, and if not it goes back to the ordinary jump for good.
/// Only for the input thread, except where noted.
final class SpaceSwipe {
    private let source: CGEventSource?
    /// Presses the ordinary shortcut. True is the Space to the right.
    var jump: ((Bool) -> Void)?
    private var moved = 0.0, width = 1710.0, last = (time: 0.0, speed: 0.0), before: Spaces?
    private(set) var isActive = false
    private static let direction = OSAllocatedUnfairLock(initialState: (way: 1.0, misses: 0))
    /// False once this has failed twice on this Mac, until Scurry starts again.
    static var works: Bool { direction.withLock { $0.misses < 2 } && Spaces.canLook }

    init(source: CGEventSource?) { self.source = source }

    /// `dx` is how far the hand has already moved.
    func begin(dx: Double, at now: Double) {
        isActive = true; moved = 0; last = (now, 0)
        width = max(CGDisplayBounds(CGMainDisplayID()).width, 800)
        before = Spaces.now(at: CGEvent(source: nil)?.location ?? .zero)
        post(1)
        move(dx: dx, at: now)
    }
    func move(dx: Double, at now: Double) {
        guard isActive else { return }
        // The pictures follow the hand, so moving left brings the Space on the right.
        let step = -dx / width * 2.2
        moved = min(max(moved + step, -1.4), 1.4)
        let dt = max(now - last.time, 0.001)
        last = (now, last.speed * 0.6 + step / dt * 0.4)
        post(2)
    }
    func end(at now: Double) {
        guard isActive else { return }
        isActive = false
        // A hand that stopped first isn't flicking.
        if now - last.time > 0.08 { last.speed = 0 }
        let goes = abs(moved) > 0.45 || (abs(last.speed) > 0.8 && last.speed * moved > 0)
        if !goes { last.speed = 0 }
        post(goes ? 4 : 8)
        guard goes, let before else { return }
        let right = moved > 0
        guard let wanted = before.neighbour(right: right) else { return }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.9) { [jump] in
            guard let after = Spaces.look(before.display) else { return }
            if after.current == wanted { Self.direction.withLock { $0.misses = 0 }; return }
            let other = before.neighbour(right: !right)
            Self.direction.withLock { d in
                // It went the other way on this macOS, so turn it round.
                if let other, after.current == other { d.way *= -1 } else { d.misses += 1 }
            }
            if after.current == before.current { jump?(right) }
        }
    }
    func cancel() { if isActive { isActive = false; last.speed = 0; post(8) } }

    /// 1 begins, 2 moves, 4 finishes and 8 goes back.
    private func post(_ phase: Int64) {
        guard let e = CGEvent(source: source), let g = CGEvent(source: source), let swipe = CGEventType(rawValue: 30), let gesture = CGEventType(rawValue: 29) else { return }
        let way = Self.direction.withLock { $0.way }, amount = moved * way
        e.type = swipe; g.type = gesture
        func whole(_ k: UInt32, _ v: Int64) { if let f = CGEventField(rawValue: k) { e.setIntegerValueField(f, value: v) } }
        func real(_ k: UInt32, _ v: Double) { if let f = CGEventField(rawValue: k) { e.setDoubleValueField(f, value: v) } }
        // 23 is the swipe that the Dock listens to, and 1 is sideways.
        whole(110, 23); whole(132, phase); whole(134, phase); whole(123, 1); whole(165, 1)
        real(124, amount); whole(135, Int64(Float(amount).bitPattern))
        let sideways = Double(Float(bitPattern: 1)); real(119, sideways); real(139, sideways)
        if phase >= 4 { real(129, last.speed * way); real(130, last.speed * way) }
        e.post(tap: .cgSessionEventTap); g.post(tap: .cgSessionEventTap)
    }
}

/// Which Space a display shows.
struct Spaces {
    var display: String, all: [UInt64], current: UInt64
    func neighbour(right: Bool) -> UInt64? {
        guard let i = all.firstIndex(of: current) else { return nil }
        let n = i + (right ? 1 : -1)
        return all.indices.contains(n) ? all[n] : nil
    }

    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static func find<T>(_ n: String, _ t: T.Type) -> T? { library.flatMap { dlsym($0, n) }.map { unsafeBitCast($0, to: t) } }
    private static let connection = find("SLSMainConnectionID", (@convention(c) () -> Int32).self)
    private static let list = find("SLSCopyManagedDisplaySpaces", (@convention(c) (Int32) -> Unmanaged<CFArray>?).self)
    static var canLook: Bool { connection != nil && list != nil }

    private static func everything() -> [Spaces] {
        guard let connection, let a = list?(connection())?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return a.compactMap { d in
            guard let id = d["Display Identifier"] as? String, let all = d["Spaces"] as? [[String: Any]], let now = (d["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? NSNumber else { return nil }
            return Spaces(display: id, all: all.compactMap { ($0["ManagedSpaceID"] as? NSNumber)?.uint64Value }, current: now.uint64Value)
        }
    }
    static func look(_ display: String) -> Spaces? { everything().first { $0.display == display } }
    static func now(at p: CGPoint) -> Spaces? {
        let all = everything()
        var d: CGDirectDisplayID = 0, n: UInt32 = 0
        // With one set of Spaces for every display, there's only one to choose.
        guard all.count > 1, CGGetDisplaysWithPoint(p, 1, &d, &n) == .success, n > 0, let uuid = CGDisplayCreateUUIDFromDisplayID(d)?.takeRetainedValue(), let text = CFUUIDCreateString(nil, uuid) as String? else { return all.first }
        return all.first { $0.display == text } ?? all.first
    }
}
