import Foundation

/// Plays macros away from everything else, so a long one never holds up another button.
public final class MacroPlayer: @unchecked Sendable {
    private struct Playing { var id: UUID; var trigger: Trigger; var task: Task<Void, Never> }
    private let lock = NSLock()
    private var playing: [Int: Playing] = [:]
    private let perform: @Sendable (Action) -> Void

    public init(perform: @escaping @Sendable (Action) -> Void) { self.perform = perform }

    /// Call for every action. Using a button again stops its macro.
    /// Returns true if there is nothing left for the caller to do.
    public func handle(_ action: Action, button: Int, trigger: Trigger) -> Bool {
        lock.withLock {
            if let old = playing.removeValue(forKey: button) {
                old.task.cancel()
                if old.trigger == trigger { return true }
            }
            guard case .macro(let steps) = action else { return false }
            let id = UUID()
            // The task can't finish before it's stored, because finishing takes the same lock.
            playing[button] = Playing(id: id, trigger: trigger, task: Task.detached(priority: .userInitiated) { [self] in
                await play(steps)
                finished(button, id)
            })
            return true
        }
    }

    public func stopAll() {
        lock.withLock { playing.values.forEach { $0.task.cancel() }; playing = [:] }
    }

    public var isPlaying: Bool { lock.withLock { !playing.isEmpty } }

    private func finished(_ button: Int, _ id: UUID) {
        lock.withLock { if playing[button]?.id == id { playing[button] = nil } }
    }

    private func play(_ steps: [MacroStep]) async {
        for step in steps.prefix(50) {
            if case .macro = step.action { continue }
            guard !Task.isCancelled else { return }
            perform(step.action)
            // A cancelled wait ends at once.
            guard (try? await Task.sleep(for: .milliseconds(min(max(step.delayMs, 0), 10_000)))) != nil else { return }
        }
    }
}
