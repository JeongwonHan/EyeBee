import Foundation

@Observable
class GazeRangeDetector {

    enum Phase: Equatable {
        case idle
        case lookLeft
        case lookRight
        case complete
    }

    // MARK: - Output

    private(set) var phase: Phase = .idle
    private(set) var isComplete: Bool = false

    // MARK: - Samples

    private var leftSamples: [Float] = []
    private var rightSamples: [Float] = []

    // MARK: - Sample collection

    /// Call every ARKit frame during calibration.
    /// Only collects samples in lookLeft / lookRight phases.
    func update(rawX: Float) {
        switch phase {
        case .lookLeft:
            leftSamples.append(rawX)
        case .lookRight:
            rightSamples.append(rawX)
        default:
            break
        }
    }

    // MARK: - Phase control

    func startLeftPhase() {
        leftSamples.removeAll()
        phase = .lookLeft
    }

    func startRightPhase() {
        rightSamples.removeAll()
        phase = .lookRight
    }

    func markComplete() {
        phase = .complete
        isComplete = true
    }

    func reset() {
        phase = .idle
        isComplete = false
        leftSamples.removeAll()
        rightSamples.removeAll()
    }

    // MARK: - Finalize

    /// Returns personal gaze range using quartile-based outlier rejection.
    /// Q1 of left samples = min, Q3 of right samples = max.
    func finalize() -> (min: Float, max: Float)? {
        guard !leftSamples.isEmpty, !rightSamples.isEmpty else { return nil }

        let sortedLeft = leftSamples.sorted()
        let sortedRight = rightSamples.sorted()

        let q1 = sortedLeft[sortedLeft.count / 4]          // Q1 of left (lower bound)
        let q3 = sortedRight[sortedRight.count * 3 / 4]    // Q3 of right (upper bound)

        return (min: q1, max: q3)
    }
}
