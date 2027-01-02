import Foundation

enum Memory {
    /// Gives free memory back to macOS, which Scurry would otherwise hold on to for next time. Waits until what's closing is gone.
    @MainActor static func giveBack() {
        Task { try? await Task.sleep(for: .seconds(1)); await Task.detached(priority: .utility) { _ = malloc_zone_pressure_relief(nil, 0) }.value }
    }
}
