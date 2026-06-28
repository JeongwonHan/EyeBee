import Foundation
import CoreGraphics

/// Pure I-VT (velocity-threshold) fixation classifier. Expects a pre-filtered point
/// (from `GazePointFilter`) via `update(filteredPoint:timestamp:)`.
final class FixationFilter {
    private let velocityThresholdDegPerSec: Double

    private var previousPoint: CGPoint?
    private var previousTimestamp: Double?

    private(set) var isFixating: Bool = false

    private(set) var filteredPoint: CGPoint = .zero   // for debug display

    init(velocityThreshold: Double = 30.0) {
        self.velocityThresholdDegPerSec = velocityThreshold
    }

    func update(filteredPoint: CGPoint, timestamp: Double) {
        self.filteredPoint = filteredPoint
        defer {
            previousPoint = filteredPoint
            previousTimestamp = timestamp
        }
        guard let prev = previousPoint, let prevTime = previousTimestamp else {
            isFixating = false
            return
        }
        let dt = timestamp - prevTime
        guard dt > 0 else { return }

        let distance = hypot(
            Double(filteredPoint.x - prev.x),
            Double(filteredPoint.y - prev.y)
        )
        // Approximate pt/s → °/s: iPad 11" at ~45 cm, 1° ≈ 40 pt
        let ptPerDegree: Double = 40.0
        let velocityDegPerSec = (distance / ptPerDegree) / dt
        isFixating = velocityDegPerSec < velocityThresholdDegPerSec
    }

    func reset() {
        previousPoint = nil
        previousTimestamp = nil
        isFixating = false
        filteredPoint = .zero
    }
}
