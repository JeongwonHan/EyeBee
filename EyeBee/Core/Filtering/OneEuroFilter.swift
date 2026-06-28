import Foundation

/// Speed-adaptive low-pass filter that smooths slow movement while preserving
/// responsiveness during fast movement.
final class OneEuroFilter {
    private let minCutoff: Double
    private let beta: Double
    private let dCutoff: Double

    private let valueFilter = LowPassFilter()
    private let derivativeFilter = LowPassFilter()
    private var lastTimestamp: Double?
    private var frequency: Double

    init(
        frequency: Double = 30.0,
        minCutoff: Double = 1.0,
        beta: Double = 0.007,
        dCutoff: Double = 1.0
    ) {
        self.frequency = max(frequency, .leastNonzeroMagnitude)
        self.minCutoff = max(minCutoff, .leastNonzeroMagnitude)
        self.beta = max(beta, 0)
        self.dCutoff = max(dCutoff, .leastNonzeroMagnitude)
    }

    func filter(_ value: Double, timestamp: Double) -> Double {
        if let lastTimestamp {
            let delta = timestamp - lastTimestamp
            if delta > 0 {
                frequency = 1.0 / delta
            }
        }
        lastTimestamp = timestamp

        let derivative = valueFilter.hasLastValue
            ? (value - valueFilter.lastRawValue) * frequency
            : 0
        let filteredDerivative = derivativeFilter.apply(
            derivative,
            alpha: Self.alpha(cutoff: dCutoff, frequency: frequency)
        )
        let cutoff = minCutoff + beta * abs(filteredDerivative)

        return valueFilter.apply(
            value,
            alpha: Self.alpha(cutoff: cutoff, frequency: frequency)
        )
    }

    func reset() {
        valueFilter.reset()
        derivativeFilter.reset()
        lastTimestamp = nil
    }

    private static func alpha(cutoff: Double, frequency: Double) -> Double {
        let samplingPeriod = 1.0 / frequency
        let timeConstant = 1.0 / (2.0 * .pi * cutoff)
        return 1.0 / (1.0 + timeConstant / samplingPeriod)
    }
}

private final class LowPassFilter {
    private(set) var hasLastValue = false
    private(set) var lastRawValue: Double = 0
    private var lastFilteredValue: Double = 0

    func apply(_ value: Double, alpha: Double) -> Double {
        lastRawValue = value

        if hasLastValue {
            let clampedAlpha = min(max(alpha, 0), 1)
            lastFilteredValue =
                clampedAlpha * value +
                (1 - clampedAlpha) * lastFilteredValue
        } else {
            lastFilteredValue = value
            hasLastValue = true
        }

        return lastFilteredValue
    }

    func reset() {
        hasLastValue = false
        lastRawValue = 0
        lastFilteredValue = 0
    }
}
