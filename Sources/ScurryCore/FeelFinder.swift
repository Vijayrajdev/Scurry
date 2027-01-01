import Foundation

/// Finds the scrolling someone likes by asking which of two samples feels better, one quality at a time.
/// The second question about a quality compares closer samples around the first answer.
public struct FeelFinder: Equatable, Sendable {
    public enum Quality: Sendable { case glide, speed, adaptive }
    public enum Answer: Sendable { case first, second, same }
    static let order: [Quality] = [.glide, .glide, .speed, .speed, .adaptive]
    public static var rounds: Int { order.count }

    public private(set) var round = 0
    private var glide = 0.5, glideStep = 0.27
    /// In doublings, so half as fast and twice as fast are equally far from normal.
    private var pace = 0.0, paceStep = 0.6
    private var adaptive = true
    private let start: ScrollSettings
    /// Which rounds show their samples the other way round, so nobody can answer out of habit.
    private let swaps: [Bool]

    public init(from start: ScrollSettings, swaps: [Bool] = (0..<Self.rounds).map { _ in .random() }) {
        self.start = start
        self.swaps = swaps
    }

    public var isDone: Bool { round >= Self.rounds }
    public var quality: Quality? { isDone ? nil : Self.order[round] }

    /// What the answers so far add up to. Direction, stretching and sideways scrolling stay as they were.
    public var settings: ScrollSettings { with(glide, pace, adaptive) }

    /// The two to compare now.
    public var samples: (first: ScrollSettings, second: ScrollSettings) {
        let pair = pair
        return isSwapped ? (pair.1, pair.0) : pair
    }

    public mutating func answer(_ a: Answer) {
        guard let quality else { return }
        if a != .same {
            let up = (a == .second) != isSwapped
            switch quality {
            case .glide: glide += up ? glideStep : -glideStep
            case .speed: pace += up ? paceStep : -paceStep
            case .adaptive: adaptive = up
            }
        }
        switch quality {
        case .glide: glideStep *= 0.45
        case .speed: paceStep *= 0.45
        case .adaptive: break
        }
        round += 1
    }

    private var isSwapped: Bool { swaps.indices.contains(round) && swaps[round] }
    private var pair: (ScrollSettings, ScrollSettings) {
        switch quality {
        case .glide: (with(glide - glideStep, pace, adaptive), with(glide + glideStep, pace, adaptive))
        case .speed: (with(glide, pace - paceStep, adaptive), with(glide, pace + paceStep, adaptive))
        case .adaptive: (with(glide, pace, false), with(glide, pace, true))
        case nil: (settings, settings)
        }
    }
    private func with(_ glide: Double, _ pace: Double, _ adaptive: Bool) -> ScrollSettings {
        var s = start
        s.smooth = true
        s.smoothness = min(max((glide * 100).rounded() / 100, 0), 1)
        s.speed = min(max((pow(2, pace) * 20).rounded() / 20, 0.25), 4)
        s.adaptive = adaptive
        return s
    }
}
