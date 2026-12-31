import Foundation

/// Hands freed memory back to macOS. Without this, malloc keeps the space of every finished
/// animation, and the app slowly grows to several times what it uses.
enum Memory {
    private static var pending: DispatchWorkItem?

    /// Waits for things to go quiet, so it never runs during an animation.
    static func trimSoon() {
        pending?.cancel()
        let work = DispatchWorkItem {
            pending = nil
            malloc_zone_pressure_relief(nil, 0)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }
}
