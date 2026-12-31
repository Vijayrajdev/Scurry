import Foundation

/// Decides what one mouse button press means. Has no clock of its own: the caller
/// passes times in and calls `fire(at:)` once `deadline` is reached.
public struct ButtonRecognizer: Sendable {
    public enum Output: Equatable, Sendable {
        case trigger(Trigger)
        /// Click has no mapping, so the caller should send the original click through.
        case replayClick
    }
    enum State: Equatable, Sendable {
        case idle
        case pressed(since: Double, dx: Double, dy: Double)
        /// Still held down, but its gesture already happened.
        case consumed
        case awaitingSecondClick(until: Double)
    }

    public static let holdTime = 0.35, doubleClickTime = 0.25, dragThreshold = 40.0

    let available: Set<Trigger>
    var state = State.idle
    public init(available: Set<Trigger>) { self.available = available }

    public var isIdle: Bool { state == .idle }
    public var isDown: Bool {
        switch state { case .pressed, .consumed: true; default: false }
    }
    public var deadline: Double? {
        switch state {
        case .pressed(let since, _, _): available.contains(.hold) ? since + Self.holdTime : nil
        case .awaitingSecondClick(let until): until
        default: nil
        }
    }

    private var click: Output { available.contains(.click) ? .trigger(.click) : .replayClick }

    public mutating func down(at time: Double) -> [Output] {
        if case .awaitingSecondClick(let until) = state {
            if time <= until { state = .consumed; return [.trigger(.doubleClick)] }
            state = .pressed(since: time, dx: 0, dy: 0)
            return [click]
        }
        state = .pressed(since: time, dx: 0, dy: 0)
        return []
    }

    /// Positive dy is downwards, as in CGEvent.
    public mutating func moved(dx: Double, dy: Double) -> [Output] {
        guard case .pressed(let since, var x, var y) = state, !available.isDisjoint(with: Trigger.drags) else { return [] }
        x += dx; y += dy
        guard max(abs(x), abs(y)) >= Self.dragThreshold else {
            state = .pressed(since: since, dx: x, dy: y); return []
        }
        state = .consumed
        let t: Trigger = abs(x) >= abs(y) ? (x < 0 ? .dragLeft : .dragRight) : (y < 0 ? .dragUp : .dragDown)
        return available.contains(t) ? [.trigger(t)] : []
    }

    public mutating func up(at time: Double) -> [Output] {
        guard case .pressed = state else { if isDown { state = .idle }; return [] }
        if available.contains(.doubleClick) {
            state = .awaitingSecondClick(until: time + Self.doubleClickTime); return []
        }
        state = .idle
        return [click]
    }

    public mutating func fire(at time: Double) -> [Output] {
        guard let deadline, time >= deadline else { return [] }
        if isDown { state = .consumed; return [.trigger(.hold)] }
        state = .idle
        return [click]
    }
}
