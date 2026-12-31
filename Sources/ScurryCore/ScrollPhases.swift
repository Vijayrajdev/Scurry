/// Groups wheel motion the way a Magic Mouse reports a finger: touching while the wheel is being
/// turned, then lifted and coasting. Apps need this to stretch past the edge and to pull to refresh.
public struct ScrollPhases: Sendable {
    public enum Phase: Equatable, Sendable {
        case began, changed, ended, coastBegan, coastChanged, coastEnded
        /// Values of the scroll-phase and momentum-phase event fields.
        public var fields: (scroll: Int64, momentum: Int64) {
            switch self {
            case .began: (1, 0)
            case .changed: (2, 0)
            case .ended: (4, 0)
            case .coastBegan: (0, 1)
            case .coastChanged: (0, 2)
            case .coastEnded: (0, 3)
            }
        }
        public var carriesMotion: Bool { self != .ended && self != .coastEnded }
    }
    enum State { case idle, touching, coasting }
    /// How long after the last notch the finger counts as lifted.
    static let release = 0.12
    var state = State.idle
    public init() {}
    public var isIdle: Bool { state == .idle }

    /// Call once per frame. `moved`: there are pixels to send. `active`: more motion will follow.
    public mutating func frame(moved: Bool, active: Bool, sinceNotch: Double) -> [Phase] {
        let turning = sinceNotch <= Self.release
        switch state {
        case .idle:
            guard moved else { return [] }
            state = .touching
            return [.began]
        case .touching where turning:
            return moved ? [.changed] : []
        case .touching:
            guard moved || active else { state = .idle; return [.ended] }
            state = .coasting
            return moved ? [.ended, .coastBegan] : [.ended]
        case .coasting where turning && moved:
            state = .touching
            return [.coastEnded, .began]
        case .coasting:
            if moved { return active ? [.coastChanged] : finish([.coastChanged]) }
            return active ? [] : finish([])
        }
    }
    private mutating func finish(_ p: [Phase]) -> [Phase] { state = .idle; return p + [.coastEnded] }

    /// Closes whatever is open, so no app is left waiting for a finger to lift.
    public mutating func cancel() -> [Phase] {
        defer { state = .idle }
        switch state { case .idle: return []; case .touching: return [.ended]; case .coasting: return [.coastEnded] }
    }
}
