import CoreGraphics
import Foundation

/// Applies independent One Euro filters to the X and Y components of a
/// screen-space gaze point.
@Observable
final class GazePointFilter {
    private let xFilter: OneEuroFilter
    private let yFilter: OneEuroFilter

    private(set) var filteredPoint: CGPoint = .zero
    private(set) var isWarmedUp = false

    init(config: GazeFilterConfig = .default) {
        xFilter = OneEuroFilter(
            frequency: config.expectedFrequency,
            minCutoff: config.minCutoff,
            beta: config.beta,
            dCutoff: config.dCutoff
        )
        yFilter = OneEuroFilter(
            frequency: config.expectedFrequency,
            minCutoff: config.minCutoff,
            beta: config.beta,
            dCutoff: config.dCutoff
        )
    }

    @discardableResult
    func filter(rawPoint: CGPoint, timestamp: Double) -> CGPoint {
        filteredPoint = CGPoint(
            x: xFilter.filter(Double(rawPoint.x), timestamp: timestamp),
            y: yFilter.filter(Double(rawPoint.y), timestamp: timestamp)
        )
        isWarmedUp = true
        return filteredPoint
    }

    func reset() {
        xFilter.reset()
        yFilter.reset()
        filteredPoint = .zero
        isWarmedUp = false
    }
}
