import Foundation

/// How long and how far counts as a gesture.
public struct GestureTiming: Equatable, Sendable {
    public var hold = 0.35, doubleClick = 0.25, drag = 40.0
    /// Dragging to snap a window shows where it will go, and waits for the button to come up.
    public var aimsSnaps = false
    /// Holding still this long shows what the button can do. nil never does.
    public var guide: Double?
    /// Longer than an unhurried click.
    public static let guideTime = 0.6
    /// How far to drag for each further step of something that repeats, such as volume.
    public static let step = 25.0
    public init() {}
}

/// Counts the notches of a wheel that's doing something other than scrolling.
public struct WheelSteps: Equatable, Sendable {
    /// A pause this long starts a new turn.
    static let pause = 0.35
    private var last = -Double.infinity, direction = 0.0, carry = 0.0
    public init() {}

    /// True when it's time to act. Actions that don't repeat act once for each turn of the wheel.
    /// Finely stepped wheels send parts of a notch, which add up to whole ones.
    public mutating func turn(_ lines: Double, at time: Double, repeats: Bool) -> Bool {
        let way = lines < 0 ? -1.0 : 1.0, isNew = way != direction || time - last > Self.pause
        last = time; direction = way
        if isNew { carry = 0; return true }
        guard repeats else { return false }
        carry += min(abs(lines), 1)
        guard carry > 0.999 else { return false }
        carry = 0
        return true
    }
}

/// Decides what one mouse button press means. Has no clock of its own: the caller
/// passes times in and calls `fire(at:)` once `deadline` is reached.
public struct ButtonRecognizer: Sendable {
    public enum Output: Equatable, Sendable {
        case trigger(Trigger)
        /// Click has no mapping, so the caller should send the original click through.
        case replayClick
        /// Letting go now would do this. nil means nothing any more.
        case aim(Trigger?)
    }
    enum State: Equatable, Sendable {
        case idle
        case pressed(since: Double, dx: Double, dy: Double)
        /// Still held down, but its gesture already happened.
        case consumed
        /// The same, after a drag that acts once.
        case dragged
        /// Dragging something that repeats. `travel` is how far since the last step.
        case stepping(sideways: Bool, travel: Double)
        case scrolling(WheelSteps)
        /// Choosing where to snap. Nothing happens until the button comes up.
        case aiming(dx: Double, dy: Double, at: Trigger?)
        case awaitingSecondClick(until: Double)
    }

    let available: Set<Trigger>
    /// The triggers whose action repeats for as long as you drag or turn the wheel.
    let repeating: Set<Trigger>
    /// Drags that wait for the button to come up.
    var waiting: Set<Trigger> = []
    let timing: GestureTiming
    var state = State.idle
    /// Whether there's anything to show in the guide, and whether this press has shown it.
    private var hasGuide: Bool, guided = false
    public init(available: Set<Trigger>, repeating: Set<Trigger> = [], timing: GestureTiming = GestureTiming()) {
        self.available = available; self.repeating = repeating; self.timing = timing
        hasGuide = timing.guide != nil && !available.isDisjoint(with: Trigger.guided)
    }
    public init(actions: [Trigger: Action], timing: GestureTiming) {
        var available = Set(actions.keys)
        // Without anything to do, turning the wheel should still scroll.
        if Trigger.wheel.allSatisfy({ (actions[$0] ?? .disabled) == .disabled }) { available.subtract(Trigger.wheel) }
        self.init(available: available, repeating: Set(actions.filter { $0.value.repeats(for: $0.key) }.keys), timing: timing)
        hasGuide = hasGuide && actions.contains { Trigger.guided.contains($0.key) && $0.value != .disabled }
        if timing.aimsSnaps { waiting = Set(actions.filter { if case .snap = $0.value { Trigger.drags.contains($0.key) } else { false } }.keys) }
    }

    public var isIdle: Bool { state == .idle }
    public var isDown: Bool {
        switch state { case .idle, .awaitingSecondClick: false; default: true }
    }
    /// A drag has passed its threshold and the button is still down.
    public var isDragging: Bool { switch state { case .dragged, .stepping, .aiming: true; default: false } }
    /// Time to show what this button can do. Any gesture, or letting go, ends it.
    public var isGuiding: Bool { if case .pressed = state { guided } else { false } }
    /// The way the mouse is being moved while the guide shows, before it's far enough to count.
    public var leaning: Trigger? {
        guard isGuiding, case .pressed(_, let x, let y) = state, max(abs(x), abs(y)) >= 10 else { return nil }
        let sideways = abs(x) >= abs(y)
        return Self.drag(sideways: sideways, sideways ? x : y)
    }
    public var deadline: Double? {
        switch state {
        case .pressed(let since, _, _): available.contains(.hold) ? since + timing.hold : hasGuide && !guided ? since + (timing.guide ?? 0) : nil
        case .awaitingSecondClick(let until): until
        default: nil
        }
    }

    private var click: Output { available.contains(.click) ? .trigger(.click) : .replayClick }

    public mutating func down(at time: Double) -> [Output] {
        guided = false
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
        if case .stepping(let sideways, var travel) = state {
            travel += sideways ? dx : dy
            var out: [Output] = []
            while abs(travel) >= GestureTiming.step {
                let t = Self.drag(sideways: sideways, travel)
                travel -= travel < 0 ? -GestureTiming.step : GestureTiming.step
                if repeating.contains(t) { out.append(.trigger(t)) }
            }
            state = .stepping(sideways: sideways, travel: travel)
            return out
        }
        if case .aiming(var x, var y, let old) = state {
            x += dx; y += dy
            let sideways = abs(x) >= abs(y), t = Self.drag(sideways: sideways, sideways ? x : y)
            // Going back to the start is a way out.
            let new = max(abs(x), abs(y)) >= timing.drag && waiting.contains(t) ? t : nil
            state = .aiming(dx: x, dy: y, at: new)
            return new == old ? [] : [.aim(new)]
        }
        guard case .pressed(let since, var x, var y) = state, !available.isDisjoint(with: Trigger.drags) else { return [] }
        x += dx; y += dy
        guard max(abs(x), abs(y)) >= timing.drag else {
            state = .pressed(since: since, dx: x, dy: y); return []
        }
        let sideways = abs(x) >= abs(y), t = Self.drag(sideways: sideways, sideways ? x : y)
        if waiting.contains(t) { state = .aiming(dx: x, dy: y, at: t); return [.aim(t)] }
        state = repeating.contains(t) ? .stepping(sideways: sideways, travel: 0) : .dragged
        return available.contains(t) ? [.trigger(t)] : []
    }
    private static func drag(sideways: Bool, _ travel: Double) -> Trigger {
        sideways ? (travel < 0 ? .dragLeft : .dragRight) : (travel < 0 ? .dragUp : .dragDown)
    }

    /// The wheel turned while this button was held. Positive is away from you.
    /// nil means it isn't used for this, so the wheel should scroll as usual.
    public mutating func scrolled(_ lines: Double, at time: Double) -> [Output]? {
        var steps: WheelSteps
        switch state {
        case .pressed where !available.isDisjoint(with: Trigger.wheel): steps = WheelSteps()
        case .scrolling(let s): steps = s
        default: return nil
        }
        let t: Trigger = lines > 0 ? .scrollUp : .scrollDown
        let act = lines != 0 && steps.turn(lines, at: time, repeats: repeating.contains(t))
        state = .scrolling(steps)
        return act && available.contains(t) ? [.trigger(t)] : []
    }

    /// Another button was pressed while this one was held. nil if that means nothing here.
    public mutating func joined(by button: Int) -> [Output]? {
        guard case .pressed = state, let t = Trigger.with(button), available.contains(t) else { return nil }
        state = .consumed
        return [.trigger(t)]
    }

    /// Waits for the button to come up without doing anything.
    public mutating func swallow() { state = .consumed }

    public mutating func up(at time: Double) -> [Output] {
        if case .aiming(_, _, let t) = state { state = .idle; return [.aim(nil)] + (t.map { [.trigger($0)] } ?? []) }
        guard case .pressed = state else { if isDown { state = .idle }; return [] }
        // Letting go is how you put the guide away, so it shouldn't also click.
        if guided { state = .idle; return [] }
        if available.contains(.doubleClick) {
            state = .awaitingSecondClick(until: time + timing.doubleClick); return []
        }
        state = .idle
        return [click]
    }

    public mutating func fire(at time: Double) -> [Output] {
        guard let deadline, time >= deadline else { return [] }
        if isDown, !available.contains(.hold) { guided = true; return [] }
        if isDown { state = .consumed; return [.trigger(.hold)] }
        state = .idle
        return [click]
    }
}

/// Notices buttons that came up without an event, for example because the mouse was unplugged.
public struct LostButtons: Sendable {
    /// Held buttons that macOS has also reported as down. It may never do so for a mouse that other software stands in for,
    /// so its word only counts once it has.
    private var confirmed: Set<Int> = []
    public init() {}

    /// `held`: what Scurry thinks is down. `isDown`: what macOS says. Returns the ones that came up.
    public mutating func check(_ held: Set<Int>, isDown: (Int) -> Bool) -> Set<Int> {
        let down = held.filter(isDown), gone = confirmed.intersection(held).subtracting(down)
        confirmed = down
        return gone
    }
}

/// Tilting the wheel sideways, which most mice report as sideways scrolling.
public struct TiltRecognizer: Sendable {
    private var steps = WheelSteps()
    public init() {}
    /// Positive is to the left. nil if tilting isn't used, so it should scroll sideways as usual.
    public mutating func tilted(_ lines: Double, at time: Double, actions: [Trigger: Action]) -> Action?? {
        guard !actions.isEmpty, lines != 0 else { return nil }
        let t: Trigger = lines > 0 ? .tiltLeft : .tiltRight
        guard let action = actions[t] else { return nil }
        return .some(steps.turn(lines, at: time, repeats: action.repeats(for: t)) ? action : nil)
    }
}
